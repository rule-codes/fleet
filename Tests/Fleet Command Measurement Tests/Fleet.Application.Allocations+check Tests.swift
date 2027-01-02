#if Command
    import Source
    import Source_Swift
    import Command
    import File_System
    import Fleet
    import Fleet_Counted
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    import struct Swift.String

    @testable import Fleet_Command

    @Test
    func `a counted suite is release-only and calls a counter's measure`() {
        let counted = """
            #if (os(macOS) || os(Linux)) && !DEBUG
                @Suite(.instance, .serialized)
                struct Performance {
                    static func count(_ body: () -> Void) -> UInt {
                        Linux.Kernel.Memory.Allocation.Count.measure(body).calls.rawValue
                    }
                }
            #endif
            """
        #expect(Fleet.Application.Allocations.isCountedSuite(counted))
        #expect(Fleet.Application.Allocations.suite(in: counted) == "Performance")

        let counter = """
            #if canImport(Darwin)
                let measured = Darwin.Memory.Allocation.Count.measure {}
            #endif
            """
        #expect(!Fleet.Application.Allocations.isCountedSuite(counter))
        #expect(!Fleet.Application.Allocations.isCountedSuite("import Testing\n"))
    }

    @Test
    func `only passed tests are counted from swift-testing's output`() {
        let output = """
            Test "a digest makes no allocation" passed after 0.001 seconds.
            Test "hex makes one allocation" failed after 0.001 seconds.
            Suite Performance passed after 0.005 seconds.
            Test run with 2 tests in 1 suite passed after 0.005 seconds.
            """
        #expect(Fleet.Application.Allocations.passed(in: output) == 1)
    }

    @Test
    func `allocations takes --check`() throws {
        let command = try Command.parse(Fleet.Application.Allocations.self, from: ["--check"], initial: .init())
        #expect(command.check)
        #expect(!command.lines)
    }

    @Test
    func `--count takes the product a hand-written file imports, of a library with no call of its own`() {
        let manifest = """
            let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"]), .library(name: "Kit Answers", targets: ["Kit Answers"])], targets: [.target(name: "Kit"), .target(name: "Kit Answers")])
            """
        let libraries = Fleet::Fleet.Counted.Manifest(manifest).libraries
        var countings = libraries.map {
            Fleet.Application.Allocations.Counting(library: $0, plan: .init(values: [], calls: [], refusals: []), declared: 1, written: [])
        }
        countings[0].written = ["/kit/Tests/Allocations/Kit/Kit.run.swift"]
        countings[0].modules = ["Kit_Answers"]
        let source = Fleet.Application.Allocations.Source(package: "kit", traits: [], support: [], checkout: "/work/kit")
        let placed = Fleet.Application.Allocations.manifest(of: countings, source: source)
        #expect(placed.contains(".product(name: \"Kit Answers\", package: \"kit\")"))
        #expect(!placed.contains("Kit Answers Allocations"))
    }

    @Test
    func `--count gives a call that stopped the run another value in place of one built from no argument, once`() {
        let manifest = """
            let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit")])
            """
        guard let library = Fleet::Fleet.Counted.Manifest(manifest).libraries.first else {
            Issue.record("no library")
            return
        }
        let source = """
            public struct Big { public init() {}; public init(_ value: Int) {} }
            public func divide(by divisor: Big) {}
            """
        var counting = Fleet.Application.Allocations.Counting(
            library: library,
            declarations: Source::Source.Swift.declarations(in: source),
            types: Source::Source.Swift.types(in: source),
            written: [],
            recorded: []
        )
        guard let test = counting.plan.calls.first(where: { $0.expression.hasPrefix("divide(") })?.test else {
            Issue.record("no call")
            return
        }
        #expect(counting.plan.bare(under: test) == ["bare Big"])
        let isTaken = counting.take(again: test)
        #expect(isTaken)
        #expect(counting.spent == ["bare Big"])
        #expect(counting.plan.calls.contains { $0.test == test })
        #expect(counting.plan.bare(under: test).isEmpty)
        let isTakenAgain = counting.take(again: test)
        #expect(!isTakenAgain)
    }

    @Test
    func `--count excepts a package with no public call or only macros, and a hand-written call covers its declaration`() {
        let manifest = """
            let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit")])
            """
        guard let library = Fleet::Fleet.Counted.Manifest(manifest).libraries.first else {
            Issue.record("no library")
            return
        }
        let empty = Fleet.Application.Allocations.Counting(library: library, plan: .init(values: [], calls: [], refusals: []), declared: 0, written: [])
        #expect(Fleet.Application.Allocations.empty([empty]))
        #expect(!empty.live)

        let macro = """
            @freestanding(expression)
            public macro splat<each T>(_ value: repeat each T) -> (repeat each T) = #externalMacro(module: "M", type: "S")
            """
        let expanded = Source::Source.Swift.declarations(in: macro)
        let macroOnly = Fleet.Application.Allocations.Counting(
            library: library,
            plan: Source::Source.Swift.plan(expanded, vocabulary: .fleet),
            declared: expanded.count { $0.kind != .enumCase && !$0.stored },
            written: []
        )
        #expect(Fleet.Application.Allocations.empty([macroOnly]))

        let source = """
            public enum Kit {
                public static func run(_ value: inout Int) -> Int { 0 }
                public static func mode(_ value: some Sendable) -> Int { 0 }
            }
            """
        let declarations = Source::Source.Swift.declarations(in: source)
        var counting = Fleet.Application.Allocations.Counting(
            library: library,
            plan: Source::Source.Swift.plan(declarations, vocabulary: .fleet),
            declared: declarations.count,
            written: ["/kit/Tests/Allocations/Kit/Kit.run.swift"]
        )
        #expect(!Fleet.Application.Allocations.empty([counting]))
        #expect(counting.live)
        counting.counts = ["Kit.run(_:)": 0]
        counting.expected = ["Kit.run(_:)": 0]
        #expect(counting.results.map(\.call) == ["Kit.run(_:)"])
        #expect(counting.results.first?.byHand == true)
        #expect(counting.uncounted.map(\.declaration) == ["Kit.mode(_:)"])
        #expect(counting.uncounted.map(\.reason) == ["its call printed no count"])

        let listed = Source::Source.Swift.declarations(in: "public enum Kit { public static func size() -> Int { 0 } }")
        let unrun = Fleet.Application.Allocations.Counting(library: library, plan: Source::Source.Swift.plan(listed, vocabulary: .fleet), declared: 1, written: [])
        #expect(unrun.uncounted.map(\.reason) == ["its call printed no count"])

        var silent = Fleet.Application.Allocations.Counting(library: library, plan: .init(values: [], calls: [], refusals: []), declared: 1, written: ["/kit/x.swift"])
        silent.byHand = ["Kit.size()"]
        #expect(silent.uncounted.map(\.reason) == ["its hand-written call printed no count"])
        silent.counts = ["Kit.size()": 0]
        #expect(silent.uncounted.isEmpty)
    }

    @Test
    func `--count --json prints one object per call and per declaration not counted`() {
        #expect(
            Fleet.Application.Allocations.line(target: "Kit", call: "Kit.name()", count: 2, expected: 1, byHand: false)
                == #"{"target":"Kit","call":"Kit.name()","count":2,"expected":1,"verdict":"over","written":"generated"}"#
        )
        #expect(
            Fleet.Application.Allocations.line(target: "Kit", declaration: "Kit.run(_:)", reason: "takes inout")
                == #"{"target":"Kit","declaration":"Kit.run(_:)","reason":"takes inout","cause":"count by hand"}"#
        )
    }

    @Test
    func `--count copies hand-written counted calls with their folders, beside the generated suite`() throws {
        let root = "/tmp/rule-allocations-copy-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
        defer { Fleet.Application.Sweep.remove(root) }
        let source = "\(root)/kit/Tests/Allocations/Kit"
        let target = "\(root)/scratch/Tests/Kit Allocations"
        try Fleet.Application.Allocations.create("\(source)/Nested")
        try Fleet.Application.Allocations.create(target)
        try Fleet.Application.Rename.write("// top\n", to: Fleet.Application.Compose.path("\(source)/Kit.run.swift"))
        try Fleet.Application.Rename.write("// nested\n", to: Fleet.Application.Compose.path("\(source)/Nested/Kit.run.swift"))
        try Fleet.Application.Rename.write("// hand\n", to: Fleet.Application.Compose.path("\(source)/Kit Allocations.swift"))
        try Fleet.Application.Rename.write("// generated\n", to: Fleet.Application.Compose.path("\(target)/Kit Allocations.swift"))

        let files = try Fleet.Application.Allocations.swiftFiles(under: source)
        #expect(files.count == 3)
        try Fleet.Application.Allocations.copy(files, from: source, into: target)

        #expect(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(target)/Written/Written Kit.run.swift")) == "// top\n")
        #expect(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(target)/Written/Nested/Written Nested Kit.run.swift")) == "// nested\n")
        #expect(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(target)/Written/Written Kit Allocations.swift")) == "// hand\n")
        #expect(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(target)/Kit Allocations.swift")) == "// generated\n")
    }

    @Test
    func `a scratch package is placed without the pins of an earlier run`() throws {
        let scratch = "/tmp/rule-allocations-pins-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
        defer { Fleet.Application.Sweep.remove(scratch) }
        try Fleet.Application.Allocations.create(scratch)
        let pins = try Fleet.Application.Compose.path("\(scratch)/Package.resolved")
        try Fleet.Application.Rename.write("{}", to: pins)
        try Fleet.Application.Allocations.place(
            [],
            source: .init(package: "kit", traits: [], support: [], checkout: nil),
            scratch: scratch
        )
        #expect(!File(pins).stat.isFile)
        #expect(File(try Fleet.Application.Compose.path("\(scratch)/Tests")).stat.isDirectory)
    }

    @Test
    func `a package outside rule-codes is taken from the repository its origin names`() async throws {
        let root = "/tmp/rule-allocations-origin-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
        defer { Fleet.Application.Sweep.remove(root) }
        try Fleet.Application.Allocations.create(root)
        for step in [["init"], ["remote", "add", "origin", "https://github.com/rule-forks/maker-kit"]] {
            let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", root] + step)
            #expect(run.code == 0, "\(step): \(run.err)")
        }
        var source = Fleet.Application.Allocations.Source(package: "kit", traits: [], support: [], checkout: nil)
        #expect(source.identity == "kit")
        source.location = try await Fleet.Application.Allocations.location(of: root)
        #expect(source.identity == "maker-kit")
        try Fleet.Application.Allocations.place([], source: source, scratch: "\(root)/scratch")
        let manifest = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/scratch/Package.swift"))
        #expect(manifest.contains(".package(url: \"https://github.com/rule-forks/maker-kit\", branch: \"main\")"))
        #expect(!manifest.contains("rule-codes/kit"))
    }

    @Test(.hang)
    func `a clone of a folder is taken from the repository that the folder's origin names`() async throws {
        let root = "/tmp/rule-allocations-clone-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
        defer { Fleet.Application.Sweep.remove(root) }
        for folder in ["kit", "second", "third", "mirrors/rule-forks/kit"] { try Fleet.Application.Allocations.create("\(root)/\(folder)") }
        let steps = [
            ["\(root)/kit", "https://github.com/rule-forks/maker-kit"], ["\(root)/second", "\(root)/kit/."], ["\(root)/third", "../second"],
        ]
        for step in steps {
            for command in [["init"], ["remote", "add", "origin", step[1]]] {
                let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", step[0]] + command)
                #expect(run.code == 0, "\(command): \(run.err)")
            }
            #expect(try await Fleet.Application.Allocations.location(of: step[0]) == "https://github.com/rule-forks/maker-kit")
        }
        for command in [["init"], ["remote", "set-url", "origin", "\(root)/mirrors/rule-forks/kit"]] {
            let folder = command == ["init"] ? "\(root)/mirrors/rule-forks/kit" : "\(root)/kit"
            let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", folder] + command)
            #expect(run.code == 0, "\(command): \(run.err)")
        }
        #expect(try await Fleet.Application.Allocations.location(of: "\(root)/third") == "https://github.com/rule-forks/kit")
    }
#endif
