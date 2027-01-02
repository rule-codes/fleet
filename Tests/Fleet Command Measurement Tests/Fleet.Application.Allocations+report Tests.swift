#if Command && os(Linux)
    import Source
    import Source_Swift
    import File_System
    import Fleet
    import Fleet_Counted
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.hang)
    struct `Fleet.Application.Allocations+report Tests` {
        typealias Allocations = Fleet.Application.Allocations
        typealias Outer = `Fleet.Application.Allocations+counted Tests`

        static let source = """
            public final class Box { public let value: Int; public init(_ value: Int) { self.value = value } }
            public enum Kit {
                @inline(never) public static func boxed(_ value: Int) -> Box { Box(value) }
                @inline(never) public static func added(_ value: Int) -> Int { value &+ 1 }
                @inline(never) public static func asked(_ value: () -> Int) -> Int { value() &+ 1 }
            }

            """

        static func built() async throws -> Allocations.Scene {
            let scene = try await Allocations.Scene(["Package.swift": Allocations.Scene.manifest.replacing("name: \"kit\"", with: "name: \"swift-kit\""), "Sources/Kit/Kit.swift": Self.source])
            Fleet.Application.Sweep.remove("\(scene.root)/bin/swift")
            for (package, module) in [("swift-kit", "Kit"), ("lower", "Lower")] {
                let folder = "\(scene.checkout)/.build/out/Intermediates.noindex/\(package).build/Release-linux-x86_64"
                try Allocations.create(folder)
                let file = "\(scene.root)/\(module).swift"
                try Fleet.Application.Compose.write(module == "Kit" ? Self.source : "public func lowered(_ value: Int) -> [Int] { [value] }\n", at: file)
                let compiled = try await Fleet.Application.Sweep.Lint.run([
                    "swiftc", "-O", "-g", "-wmo", "-parse-as-library", "-module-name", module, "-c", file, "-o", "\(folder)/\(module).o",
                ])
                #expect(compiled.code == 0, "\(compiled.err)")
            }
            return scene
        }

        @Test
        func `the functions that can allocate are counted for the package, and named with their lines where asked`() async throws {
            let scene = try await Self.built()
            defer { scene.remove() }
            let (plain, said) = try await Outer.run(.init(count: false), in: scene, exits: 0)
            #expect(plain.count == 1, "\(said)")
            let counts = try #require(plain.first).split(whereSeparator: { !$0.isNumber }).compactMap { Swift.Int($0) }
            try #require(counts.count == 4)
            #expect(plain[0] == "kit: \(counts[0]) of \(counts[1]) Swift functions can allocate; \(counts[2]) unknown; \(counts[3]) with no allocation call found")
            #expect(counts[0] > 0 && counts[2] > 0 && counts[3] > 0)
            #expect(counts[0] + counts[2] + counts[3] == counts[1])

            let every = try await Outer.run(.init(count: false, lines: true, all: true), in: scene, exits: 0).lines
            #expect(every.prefix(2).map { $0.prefix { $0 != ":" } } == ["kit", "lower"])
            let names = every.dropFirst(2).filter { !$0.hasPrefix("    ") }
            #expect(names.count == counts[0])
            #expect(names == names.sorted())
            #expect(names.allSatisfy { $0.contains("3Kit") }, "\(names)")
            #expect(every.first == plain.first)
            #expect(every.contains { $0.hasPrefix("    ") && $0.hasSuffix("Kit.swift:3") }, "\(every)")
        }

        @Test
        func `a package without a release build is told to make one`() async throws {
            let scene = try await Allocations.Scene()
            defer { scene.remove() }
            let said = try await Outer.run(.init(count: false), in: scene, exits: 2).said
            #expect(said.contains("no release object files under .build/out/Intermediates.noindex: run swift build -c release first"))
        }

        @Test
        func `a report from a folder that is gone says so`() async throws {
            let scene = try await Allocations.Scene()
            defer { scene.remove() }
            let ended = await #expect(processExitsWith: .exitCode(2), observing: [\.standardErrorContent]) { [scene = scene as Allocations.Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    scene.remove()
                    var command = Allocations()
                    try await command.run()
                }
            }
            let said = Swift.String(decoding: try #require(ended).standardErrorContent, as: Swift.UTF8.self)
            #expect(said.contains("cannot resolve the current directory: "))
        }

        @Test
        func `a file that is no object, and a manifest SwiftPM cannot read, end the report by name`() async throws {
            let scene = try await Self.built()
            defer { scene.remove() }
            try scene.write(["Package.swift": "let package = nothing\n"])
            #expect(try await Outer.run(.init(count: false), in: scene, exits: 2).said.contains("SwiftPM cannot read the manifest of \(scene.checkout): "))
            try scene.write([".build/out/Intermediates.noindex/swift-kit.build/Release-linux-x86_64/Bad.o": "no object"])
            #expect(try await Outer.run(.init(count: false), in: scene, exits: 2).said.contains("cannot read the object files: "))
        }

        @Test
        func `only Swift's own names outside the standard library count as a package's functions`() {
            for (name, isOwn) in [
                ("$s3Kit4boxedyyF", true), ("_$s3Kit4boxedyyF", true), ("$sSo8NSObjectC", true), ("$sSS5countSivg", false),
                ("$ss5printyyF", false), ("main", false), ("__$s3Kit", false),
            ] {
                #expect(Allocations.isOwnSwift(name) == isOwn, "\(name)")
            }
        }

        @Test
        func `the package of an object is the folder of its intermediates`() {
            #expect(Allocations.package(of: "/b/out/Intermediates.noindex/kit.build/Release/Kit.o") == "kit")
            #expect(Allocations.package(of: "/b/out/Intermediates.noindex/kit/Release/Kit.o") == "kit")
            #expect(Allocations.package(of: "/b/out/Intermediates.noindex").isEmpty)
            #expect(Allocations.package(of: "/b/Kit.o").isEmpty)
        }

        @Test
        func `only the objects of a release build are read, in the order of their paths`() throws {
            let root = "/tmp/rule-allocations-objects-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(root) }
            for (file, text) in [("b/Release/B.o", "b"), ("a/Release-linux-x86_64/A.o", "a"), ("a/Debug/A.o", "d"), ("a/Release/A.swift", "s")] {
                try Allocations.create("\(root)/\(file.split(separator: "/").dropLast().joined(separator: "/"))")
                try Fleet.Application.Compose.write(text, at: "\(root)/\(file)")
            }
            let objects = try Allocations.objects(under: root)
            #expect(objects.map(\.label) == ["\(root)/a/Release-linux-x86_64/A.o", "\(root)/b/Release/B.o"])
            #expect(objects.map(\.bytes) == [Swift.Array("a".utf8), Swift.Array("b".utf8)])
            #expect(try Allocations.objects(under: "\(root)/absent").isEmpty)
            #expect(try Allocations.folders(of: root).map(Allocations.basename) == ["a", "b"])
            let file = "\(root)/b/Release/B.o"
            for refused in [
                #expect(throws: Fleet::Fleet.Error.self) { try Allocations.objects(under: file) },
                #expect(throws: Fleet::Fleet.Error.self) { try Allocations.folders(of: file) },
            ] {
                #expect(refused.map { "\($0)" }?.contains("cannot list \(file): ") == true)
            }
            let unread = #expect(throws: Fleet::Fleet.Error.self) { try Allocations.bytes(at: root) }
            #expect(unread.map { "\($0)" }?.contains("cannot read \(root): ") == true)
            #expect(Allocations.basename("/") == "/")
        }
    }
#endif
