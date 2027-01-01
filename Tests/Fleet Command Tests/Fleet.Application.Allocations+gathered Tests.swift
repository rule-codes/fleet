#if Command
    import Source
    import Source_Swift
    import File_System
    import Git
    import Fleet
    import Fleet_Counted
    import Tagged
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations+gathered Tests` {
        typealias Allocations = Fleet.Application.Allocations

        static func placed(_ files: [Swift.String: Swift.String]) throws -> Swift.String {
            let root = "/tmp/rule-allocations-gathered-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            for (path, text) in files {
                try Allocations.create("\(root)/\(path.split(separator: "/").dropLast().joined(separator: "/"))")
                try Fleet.Application.Rename.write(text, to: Fleet.Application.Compose.path("\(root)/\(path)"))
            }
            return root
        }

        static let manifest = """
            let package = Package(
                name: "kit",
                products: [
                    .library(name: "Kit", targets: ["Kit"]),
                    .library(name: "Kit Lower", targets: ["Kit Lower"]),
                    .library(name: "Kit Test Support", targets: ["Kit Test Support"]),
                ],
                dependencies: [.package(url: "https://github.com/rule-codes/lower", branch: "main")],
                targets: [.target(name: "Kit"), .target(name: "Kit Lower"), .target(name: "Kit Test Support")]
            )

            """

        @Test
        func `a value the package states is used, and a type of its other targets is known`() throws {
            let root = try Self.placed([
                "Package.swift": Self.manifest,
                "Sources/Kit/Kit.swift": """
                @_exported public import Kit_Lower
                #if canImport(Lower)
                public import Lower
                #endif
                public struct Sealed {}
                public protocol Working {}
                public struct Worker: Working { public init() {} }
                public enum Kit {
                    public static func open(_ value: Sealed) -> Int { 0 }
                    public static func low(_ value: Low) -> Int { 0 }
                    public static func made(_ value: any Making) -> Int { 0 }
                    public static func worked(_ value: any Working) -> Int { 0 }
                }

                """,
                "Sources/Kit Lower/Low.swift": "public struct Low { public init(_ value: Int) {} }\npublic protocol Making { func make() }\n",
                "Sources/Kit/Never.swift": "#if Never\npublic func never() {}\n#endif\n",
                "Sources/Kit Test Support/Made.swift": "public struct Made: Making { public init() {}\npublic func make() {} }\n",
                "Tests/Allocations/Empty/README.md": "",
                "Tests/Allocations/Values.swift": "enum Values { static let sealed: Sealed = Stated.sealed }\n",
                "Tests/Allocations/Kit/Kit.low.swift": """
                import Lower
                extension Allocations {
                    @Test func low() { Self.record("Kit.low(_:)", expected: 0) {} }
                    @Test func other() { for name in names() { Self.record(name, expected: 0) {} } }
                }

                """,
            ])
            defer { Fleet.Application.Sweep.remove(root) }
            let (source, countings) = try Allocations(count: true, path: root, limit: 7).gathered()
            #expect(source.support == ["Kit Test Support"])
            #expect(source.locations == ["lower": "https://github.com/rule-codes/lower"])
            #expect(source.unread.isEmpty)
            #expect(countings.map(\.library.target) == ["Kit", "Kit Lower"])
            let kit = try #require(countings.first { $0.library.target == "Kit" })
            #expect(kit.plan.values.contains { $0.expression.contains("Stated.sealed") } || kit.plan.calls.contains { $0.expression.contains("Stated.sealed") }, "\(kit.plan)")
            #expect(kit.plan.calls.map(\.declaration).contains("Kit.made(_:)"))
            #expect(kit.plan.calls.map(\.declaration).contains("Kit.worked(_:)"))
            #expect(kit.byHand == ["Kit.low(_:)"])
            #expect(kit.imports == ["Kit_Lower"])
            #expect(kit.guarded == ["Lower"])
            #expect(kit.modules.contains("Lower"))
            #expect(kit.unread.count == 1)
            #expect(kit.failures.contains { $0.hasPrefix("the hand-written count ") && $0.contains("names its declaration in a way that is not read") })
            #expect(kit.limit == 7)
        }

        @Test
        func `a type of a package beneath is learned from its checkout, and the package itself is not read twice`() throws {
            let root = try Self.placed([
                "kit/Package.swift": Self.manifest,
                "kit/Sources/Kit/Kit.swift": "public import Elsewhere\npublic import Lower\npublic enum Kit { public static func low(_ value: Low) -> Int { 0 } }\n",
                "kit/Sources/Kit Lower/Lowered.swift": "public import Lower\npublic enum Lowered { public static func low(_ value: Low) -> Int { 0 } }\n",
                "checkouts/lower/Package.swift": #"let package = Package(name: "lower", products: [.library(name: "Lower", targets: ["Lower"])], targets: [.target(name: "Lower")])"#,
                "checkouts/lower/Sources/Lower/Low.swift": "@_exported public import Lowest\npublic struct Low { public init(_ value: Lowest) {} }\n",
                "checkouts/lowest/Package.swift": #"let package = Package(name: "lowest", products: [.library(name: "Lowest", targets: ["Lowest"])], targets: [.target(name: "Lowest")])"#,
                "checkouts/lowest/Sources/Lowest/Lowest.swift": "public struct Lowest { public init() {} }\n",
                "checkouts/kit/Package.swift": Self.manifest,
                "checkouts/empty/README.md": "",
                "checkouts/other/Package.swift": #"let package = Package(name: "other", products: [.library(name: "Lower", targets: ["Lower"])], targets: [.target(name: "Lower")])"#,
            ])
            defer { Fleet.Application.Sweep.remove(root) }
            var (source, countings) = try Allocations(count: true, path: "\(root)/kit").gathered()
            let index = try #require(countings.firstIndex { $0.library.target == "Kit" })
            #expect(!countings[index].plan.calls.contains { $0.declaration == "Kit.low(_:)" })
            countings[index].modules = ["Lower", "Unknown"]
            countings[index].unread = ["kept"]
            try Allocations.learn(&countings, from: "\(root)/checkouts", package: "Kit", locations: source.locations)
            #expect(countings[index].plan.calls.contains { $0.declaration == "Kit.low(_:)" })
            #expect(countings.first { $0.library.target == "Kit Lower" }?.plan.calls.map(\.declaration) == ["Lowered.low(_:)"])
            #expect(countings[index].foreign.map { "\($0.product) \($0.location)" } == ["Lower https://github.com/rule-codes/lower"])
            #expect(countings[index].modules == ["Lower", "Unknown"] && countings[index].unread == ["kept"] && countings[index].imports == ["Elsewhere", "Lower"])

            let before = countings[index].plan
            source.locations = [:]
            try Allocations.learn(&countings, from: "\(root)/absent", package: "Kit", locations: [:])
            #expect(countings[index].plan == before)
        }

        @Test
        func `a hand-written call takes a module that only the package's tests take`() throws {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    dependencies: [.package(url: "https://github.com/rule-codes/chance", branch: "main")],
                    targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests", dependencies: ["Kit", .product(name: "Chance", package: "chance")])]
                )

                """
            let root = try Self.placed([
                "kit/Package.swift": manifest,
                "kit/Sources/Kit/Kit.swift": "public enum Kit { public static func one() -> Int { 1 } }\n",
                "kit/Tests/Allocations/Kit/Kit.one.swift": "import Chance\nextension Allocations {}\n",
                "checkouts/chance/Package.swift": #"let package = Package(name: "chance", products: [.library(name: "Chance", targets: ["Chance"])], targets: [.target(name: "Chance")])"#,
                "checkouts/chance/Sources/Chance/Chance.swift": "public struct Chance {}\n",
            ])
            defer { Fleet.Application.Sweep.remove(root) }
            var (source, countings) = try Allocations(count: true, path: "\(root)/kit").gathered()
            try Allocations.learn(&countings, from: "\(root)/checkouts", package: "kit", locations: source.locations)
            #expect(countings.flatMap(\.foreign).map { "\($0.product) \($0.location)" } == ["Chance https://github.com/rule-codes/chance"])
        }

        @Test
        func `a name of the standard library that targets declare too is that of the own target, then of another`() throws {
            let root = try Self.placed([
                "Package.swift": Self.manifest,
                "Sources/Kit/A.swift": "#if os(Linux)\npublic struct Set {}\n#endif\n",
                "Sources/Kit/B.swift": "#if os(macOS)\npublic struct Set {}\n#endif\n",
                "Sources/Kit Lower/A.swift": "public struct Set {}\n#if os(Linux)\npublic struct Array {}\n#endif\n",
                "Sources/Kit Lower/B.swift": "#if os(macOS)\npublic struct Array {}\n#endif\n",
            ])
            defer { Fleet.Application.Sweep.remove(root) }
            let kit = try #require(try Allocations(count: true, path: root).gathered().countings.first { $0.library.target == "Kit" })
            #expect(kit.types.shadowing == ["Set": "Kit", "Array": "Kit_Lower"])
        }

        @Test
        func `what another target's file declares is read once, however many libraries there are`() throws {
            let root = try Self.placed([
                "Package.swift": Self.manifest,
                "Sources/Kit/Kit.swift": "public enum Kit {}\n",
                "Sources/Kit Lower/Low.swift": "public enum Low {}\n",
                "Sources/Kit Lower/Lower.swift": "public enum Lower {}\n",
                "Sources/Kit Test Support/Made.swift": "public enum Made {}\n",
            ])
            defer { Fleet.Application.Sweep.remove(root) }
            var read: [Swift.String] = []
            let (_, countings) = try Allocations(count: true, path: root).gathered(at: root, written: nil) { text, module, traits in
                read.append(text)
                return Allocations.known(text, module: module, traits: traits)
            }
            #expect(countings.count == 2)
            #expect(read.sorted() == ["public enum Kit {}\n", "public enum Low {}\n", "public enum Lower {}\n"])
        }

        @Test
        func `a scratch package holds the files its suites need, and nothing of an earlier run`() throws {
            let root = try Self.placed([
                "Package.swift": Self.manifest,
                "Sources/Kit/Kit.swift": "public enum Kit { public static func size() -> Int { 0 } }\n",
                "Sources/Kit Lower/Low.swift": "public enum Low { public static func size() -> Int { 0 } }\n#if os(Windows)\npublic func only() -> Int { 0 }\n#endif\n",
                "scratch/Tests/Old Allocations/Old.swift": "",
            ])
            defer { Fleet.Application.Sweep.remove(root) }
            let scratch = "\(root)/scratch"
            var (source, countings) = try Allocations(count: true, path: root).gathered()
            let lower = try #require(countings.firstIndex { $0.library.target == "Kit Lower" })
            countings[lower].shadowed = ["Token"]
            source.location = nil
            try Allocations.place(countings, source: source, scratch: scratch)
            func text(_ file: Swift.String) -> Swift.String? { Fleet.CI.Command.text(atPath: "\(scratch)/\(file)") }
            #expect(
                try Allocations.files(under: "\(scratch)/Tests") { _ in true }.map { $0.dropFirst(scratch.count + 7) } == [
                    "Kit Allocations/Kit Allocations.swift", "Kit Lower Allocations/Kit Lower Allocations.swift",
                    "Kit Lower Allocations/\(Fleet::Fleet.Counted.Suite.names)", "Kit Lower Allocations/Platform.swift",
                ]
            )
            #expect(text("Tests/Kit Lower Allocations/\(Fleet::Fleet.Counted.Suite.names)") == countings[lower].names)
            #expect(text("Tests/Kit Lower Allocations/Platform.swift")?.contains("#if (os(Windows))") == true)
            let callgrind = "Sources/\(Fleet::Fleet.Counted.Callgrind.target)"
            #expect(text("\(callgrind)/callgrind.c") == Fleet::Fleet.Counted.Callgrind.source)
            #expect(text("\(callgrind)/include/callgrind.h") == Fleet::Fleet.Counted.Callgrind.header)
        }

        @Test
        func `the settings of an earlier run are taken away where the checkout has none`() throws {
            let root = try Self.placed(["a/mirrors.json": "{}", "scratch/mirrors.json": "old"])
            defer { Fleet.Application.Sweep.remove(root) }
            try Allocations.mirror(from: "\(root)/a/mirrors.json", to: "\(root)/scratch/new/mirrors.json")
            #expect(Fleet.CI.Command.text(atPath: "\(root)/scratch/new/mirrors.json") == "{}")
            try Allocations.mirror(from: "\(root)/absent.json", to: "\(root)/scratch/mirrors.json")
            #expect(Fleet.CI.Command.text(atPath: "\(root)/scratch/mirrors.json") == nil)
        }

        @Test
        func `a file of another folder is copied by its name`() throws {
            let root = try Self.placed(["other/Kit.swift": "// a\n"])
            defer { Fleet.Application.Sweep.remove(root) }
            try Allocations.copy(["\(root)/other/Kit.swift"], from: "\(root)/kit", into: "\(root)/into")
            #expect(Fleet.CI.Command.text(atPath: "\(root)/into/Written/Written Kit.swift") == "// a\n")
        }

        @Test
        func `a folder that cannot be made and a name that is no file's are refused by name`() throws {
            let root = try Self.placed(["file": ""])
            defer { Fleet.Application.Sweep.remove(root) }
            let folder = #expect(throws: Fleet::Fleet.Error.self) { try Allocations.create("\(root)/file/folder") }
            #expect(folder.map { "\($0)" }?.contains("cannot create \(root)/file/folder: ") == true)
            let name = #expect(throws: Fleet::Fleet.Error.self) { try Allocations.component("a/b") }
            #expect(name.map { "\($0)" }?.contains("not a file name: a/b: ") == true)
        }

        @Test
        func `the name of a suite is that of the struct after its attribute, and Performance where it has none`() throws {
            #expect(Allocations.suite(in: "@Suite(.serialized) struct Speed_1: Sendable {}") == "Speed_1")
            #expect(Allocations.suite(in: "struct Speed {}") == nil)
            #expect(Allocations.suite(in: "@Suite enum Speed {}") == nil)
            #expect(Allocations.suite(in: "@Suite struct `a b` {}") == nil)
            #expect(!Allocations.isCountedSuite(""))
            #expect(!Allocations.isCountedSuite("#if DEBUG\nAllocation.Count.measure"))
            #expect(!Allocations.isCountedSuite("#if !DEBUG\n"))
            let root = try Self.placed(["A.swift": "#if !DEBUG\nAllocation.Count.measure\n#endif\n", "B.swift": "@Suite struct Other {}\n", "C.md": "#if !DEBUG\nAllocation.Count.measure"])
            defer { Fleet.Application.Sweep.remove(root) }
            #expect(try Allocations.countedSuites(under: root, where: Allocations.isCountedSuite) == ["Performance"])
            #expect(try Allocations.countedSuites(under: "\(root)/absent", where: Allocations.isCountedSuite).isEmpty)
        }
    }
#endif
