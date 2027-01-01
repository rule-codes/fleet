#if Command && os(Linux)
    import Path
    import Test
    import Test_Mutation
    import Test_Apple_Stream
    import Fleet
    import Git
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Break.Trial.baselines Tests` {
        typealias Trial = Fleet.Application.Break.Trial

        static let manifest = """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(name: "shapes", targets: [.target(name: "Shapes"), .testTarget(name: "Shapes Tests", dependencies: ["Shapes"])])
            """

        static let side = """
            public enum Side {
                public static func isLong(_ length: Int) -> Bool { length > 10 }
                public static func isWide(_ width: Int) -> Bool { width > 20 }
                public static func isDeep(_ depth: Int) -> Bool { depth > 30 }
            }
            """

        static let own = """
            import Shapes
            import Testing
            @Test func isLong() { #expect(Side.isLong(11) && !Side.isLong(10)) }
            @Test func deep() { #expect(Side.isDeep(40) && !Side.isDeep(5)) }
            @Test func wide() { #expect(Side.isWide(30)) }
            """

        static let other = """
            import Shapes
            import Testing
            @Test func isWide() { #expect(Side.isWide(21) && !Side.isWide(20)) }
            """

        static let missed = """
            public enum Side {
                public static func isLong(_ length: Int) -> Bool { length > 10 }
                public static func isHigh(_ height: Int) -> Bool { height > 40 }
            }
            """

        static let failing = """
            import Foundation
            import Shapes
            import Testing
            @Test func isLong() { #expect(Side.isLong(11) && !Side.isLong(10)) }
            @Test func high() { _ = Side.isHigh(1) }
            @Test func broken() { #expect(ProcessInfo.processInfo.environment["TEST_MUTATION"] == nil) }
            @Test func cracked() { #expect(ProcessInfo.processInfo.environment["TEST_MUTATION"] == nil) }
            """

        static let beside = """
            import Testing
            @Test func beside() { #expect(Bool(true)) }
            """

        @Test(.hang)
        func `a change that no test file notices is tried in a debug build too, and tests that fail unbroken are named`() async throws {
            let root = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/break tests/missed"
            Fleet.Application.Sweep.remove(root)
            for directory in ["Sources/Shapes", "Tests/Shapes Tests"] { try Fleet.Application.Compose.make("\(root)/\(directory)") }
            try Fleet.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
            try Fleet.Application.Compose.write(Self.missed, at: "\(root)/Sources/Shapes/Side.swift")
            try Fleet.Application.Compose.write(Self.failing, at: "\(root)/Tests/Shapes Tests/Side Tests.swift")
            try Fleet.Application.Compose.write(Self.beside, at: "\(root)/Tests/Shapes Tests/Other Tests.swift")

            var trial = try await Trial(root: root, build: "\(root)/.build", bodies: false)
            trial.apart = 0
            let regions = try await trial.regions()
            let outcome = try await trial.tried(regions.all)
            #expect(outcome.unnoticed.map(\.change).contains("`height > 40`: > became >="), "\(outcome.unnoticed.map(\.change)) \(outcome.refused.map(\.change)) \(outcome.tried) \(outcome.noticed) \(outcome.failure.map { "\($0)" } ?? "")")
            #expect(outcome.unsteady.map { "\($0.0.name) \($0.1)" } == ["broken() release", "cracked() release", "broken() debug", "cracked() debug"])
            #expect(outcome.debug.noticed == 0)
        }

        @Test func `the test files named for a source file come first, and the others by how much of the name they share`() {
            let files = ["A.B Tests.swift", "A.C Tests.swift", "A.C+late Tests.swift", "Z Tests.swift"]
            let ordered = Trial.ordered(files, for: "Sources/A/A.C.swift")
            #expect(ordered.own == ["A.C Tests.swift", "A.C+late Tests.swift"])
            #expect(ordered.rest == ["A.B Tests.swift", "Z Tests.swift"])
            #expect(Trial.filter("A.C+late Tests.swift") == ["--filter", #"/A\.C\+late Tests\.swift:"#])
        }

        @Test func `the same change twice in one declaration has two keys in a record`() throws {
            let source = "enum E {\n    static func f(_ x: Int) -> Int {\n        print(x)\n        print(x)\n        return x\n    }\n}\n"
            let breaks = Test::Test.Mutation.Source(source, file: "Sources/E/E.swift").mutations.filter { $0.change == "`print(x)` deleted" }
            #expect(Swift.Set(Fleet.Application.Break.Record.keys(breaks).values).count == 2)
        }

        @Test(.hang)
        func `a change the tests of its file miss is tried with the others, and a record keeps the verdicts for the next run`() async throws {
            let root = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/break tests/grouped"
            Fleet.Application.Sweep.remove(root)
            for directory in ["Sources/Shapes", "Tests/Shapes Tests"] { try Fleet.Application.Compose.make("\(root)/\(directory)") }
            try Fleet.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
            try Fleet.Application.Compose.write(Self.side, at: "\(root)/Sources/Shapes/Side.swift")
            try Fleet.Application.Compose.write(Self.own, at: "\(root)/Tests/Shapes Tests/Side Tests.swift")
            try Fleet.Application.Compose.write(Self.other, at: "\(root)/Tests/Shapes Tests/Other Tests.swift")

            var trial = try await Trial(root: root, build: "\(root)/.build", bodies: false)
            trial.apart = 0
            trial.record = "\(root)/record"
            trial.most = 1
            let regions = try await trial.regions()
            let first = try await trial.tried(regions.all)
            #expect(first.tried == 1)
            #expect(first.waiting == 2)
            #expect(first.noticed == 1)

            trial.most = 0
            let second = try await trial.tried(regions.all)
            #expect(second.tried == 3)
            #expect(second.waiting == 0)
            #expect(second.noticed == 3)
            #expect(second.running.milliseconds > 0)
            #expect(second.unnoticed.isEmpty)
        }
    }
#endif
