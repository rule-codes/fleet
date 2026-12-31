#if Command
    import Source
    import Source_Swift
    import File_System
    import Git
    import Package
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted Tests` {
        static let source = """
            extension Kit {
                public enum Mode: Sendable {
                    case fast
                    case slow(Int)
                }

                public struct Box: Sendable {
                    public let size: Int
                    public init(size: Int, mode: Kit.Mode) { self.size = size }
                    public var doubled: Int { size * 2 }
                    public func name(prefix: String) -> String { prefix }
                    public static func make(_ count: UInt8) -> Box { Box(size: Int(count), mode: .fast) }
                    public mutating func grow() -> Int { 0 }
                    func hidden() -> Int { 0 }
                    @available(*, deprecated, renamed: "doubled")
                    public var twice: Int { doubled }
                    public func parse() throws -> Int { 0 }
                    public func map<T>(_ value: T) -> T { value }
                    public func run(_ body: () -> Void) -> Int { 0 }
                }

                struct Internal {
                    public static func secret() -> Int { 0 }
                }
            }

            public func top(_ flag: Bool) -> Int { 0 }

            extension Kit {
                public struct Shelf: Sendable {
                    public init(_ boxes: [Box]) {}
                    public init?(label: String) { nil }
                    public var count: Int { 0 }
                }
            }
            """

        @Test
        func `a suite is guarded by !DEBUG, counts with the counter, and names its struct after @Suite`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let first = suite.text.split(separator: "\n").first.map(Swift.String.init) ?? ""
            #expect(first.hasPrefix("#if") && first.contains("!DEBUG"))
            #expect(suite.text.contains("private typealias Counted_Count = Linux.Memory.Allocation.Count"))
            #expect(suite.text.contains("@Suite(.serialized, Watched())\n    struct Allocations {"))
            #expect(suite.text.contains("Self.record(\"top(_:) makes no allocation\", expected: 0) { Benchmark.consume(top(Self."))
            #expect(suite.text.contains("Self.record(\"Kit.Box.name(prefix:) makes at most one allocation\", expected: 1)"))
            #expect(suite.text.contains("static func record(_ call: Swift.String, expected: Swift.UInt, _ body: () -> Swift.Void) {"))
        }

        @Test
        func `a suite counts every thread of the process and keeps the least of several counts`() {
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: Source::Source.Swift.plan([], vocabulary: .fleet))
            #expect(suite.text.contains("let before = Self.settled()\n            body()\n            let after = Self.settled()"))
            #expect(!suite.text.contains("Count.measure"))
            #expect(suite.text.contains("static let samples = \(Fleet.Counted.Suite.samples)"))
            #expect(suite.text.contains("let counted = Self.least(bodies)"))
        }

        @Test
        func `a suite throws once before any counted call`() {
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: Source::Source.Swift.plan([], vocabulary: .fleet))
            #expect(suite.text.contains("_ = Self.firstThrow\n            let watch"))
        }

        @Test
        func `a value the compiler refuses takes the calls that use it`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            guard let box = plan.values.first(where: { $0.type == "Kit.Box" }) else {
                Issue.record("no value of Kit.Box")
                return
            }
            let line = suite.owners.first { $0.value == box.name }?.key ?? 0
            let output = "/x/Tests/Kit Tests/Kit Allocations Tests.swift:\(line):20: error: cannot find 'Kit' in scope\n"
            let outcome = Fleet.Counted.Outcome.build(output, file: File.Path.Component(unchecked: "Kit Allocations Tests.swift"), suite: suite)
            #expect(outcome.failed == [box.name])
            #expect(!outcome.elsewhere)
            let kept = plan.removing(values: outcome.failed, calls: [])
            #expect(!kept.calls.contains { $0.declaration == "Kit.Box.doubled" })
            #expect(kept.calls.contains { $0.declaration == "top(_:)" })
            #expect(!kept.values.contains { $0.name == box.name })
        }

        @Test
        func `a value that throws while it is built is named by the line of its try`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            guard let box = plan.values.first(where: { $0.type == "Kit.Box" }) else {
                Issue.record("\(plan.values.map(\.type))")
                return
            }
            let line = suite.owners.first { $0.value == box.name }?.key ?? 0
            let output = "Kit_Allocations/Kit Allocations.swift:\(line): Fatal error: 'try!' expression unexpectedly raised an error: Kit.Failure()\n"
            let outcome = Fleet.Counted.Outcome.run(output, file: File.Path.Component(unchecked: "Kit Allocations.swift"), suite: suite)
            #expect(outcome.trapped == box.name)
        }

        @Test
        func `a record name built by interpolation is left to the count the run prints`() {
            let text = #"""
                Self.record("Kit.\(name).encode(to:)", expected: 1) {}
                Self.record("Kit.Box.doubled", expected: 0) {}
                """#
            #expect(Fleet.Counted.Records(in: [text]).names == ["Kit.Box.doubled"])
        }

        @Test
        func `each call's printed count is read, and a run that stopped names its call`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let name = plan.calls.first { $0.declaration == "Kit.Box.name(prefix:)" }?.test ?? ""
            let top = plan.calls.first { $0.declaration == "top(_:)" }?.test ?? ""
            #expect(suite.text.contains("Swift.print(\"counted\\t\\(call)\\t\\(count)\\t\\(expected)\\tKit\")"))
            let output = """
                ◇ Test "\(name)" started.
                counted\t\(name)\t3\t1\tKit
                counted\tKit.Box.map(_:)\t0\t0\tKit
                counted\tOther.call()\t5\t0\tOther
                ✘ Test "\(name)" failed after 0.001 seconds with 1 issue.
                ◇ Test "\(top)" started.
                """
            let outcome = Fleet.Counted.Outcome.run(output, file: File.Path.Component(unchecked: "Kit Allocations.swift"), suite: suite)
            #expect(outcome.counted[name] == 3)
            #expect(outcome.counted["Kit.Box.map(_:)"] == 0)
            #expect(outcome.counted["Other.call()"] == nil)
            #expect(outcome.crashed == top)
        }

        @Test
        func `a call that does not return within the limit ends the run, and its timed-out line names it`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan, limit: 5)
            #expect(suite.text.contains("static let secondsPerCall = 5"))
            #expect(suite.text.contains("let watch = DispatchWorkItem { Self.timedOut(call) }"))
            #expect(suite.text.contains("Swift.print(\"timedout\\t\\(call)\\t\\(Self.secondsPerCall)\\tKit\")"))
            #expect(suite.text.contains("_exit(1)"))
            let name = plan.calls.first { $0.declaration == "Kit.Box.name(prefix:)" }?.test ?? ""
            let output = """
                ◇ Test "\(name)" started.
                timedout\t\(name)\t5\tKit
                timedout\tOther.call()\t5\tOther
                """
            let outcome = Fleet.Counted.Outcome.run(output, file: File.Path.Component(unchecked: "Kit Allocations.swift"), suite: suite)
            #expect(outcome.timedOut == [name])
            #expect(outcome.counted[name] == nil)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: Source::Source.Swift.Plan.Refusal.timedOut) == .hand)
        }

        @Test
        func `the scratch package names the counted package by URL, with a test target for each library`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [
                        .library(name: "Kit", targets: ["Kit Core"]),
                    ],
                    targets: [
                        .target(name: "Kit Core", path: "Sources/Core"),
                    ]
                )
                """
            let libraries = Fleet.Counted.Manifest(manifest).libraries
            #expect(Fleet.Counted.Manifest(manifest).name == "kit")
            #expect(Fleet.Counted.Manifest(#".testTarget(name: "Kit Tests"), .target(name: "Kit")"#).tests == ["Kit Tests"])
            #expect(libraries.map(\.target) == ["Kit Core"])
            #expect(libraries.map(\.product) == ["Kit"])
            #expect(libraries.map(\.path) == ["Sources/Core"])
            let scratch = Fleet.Counted.Scratch.manifest(package: "kit", libraries: libraries)
            #expect(scratch.contains(".package(url: \"https://github.com/rule-codes/kit\", branch: \"main\"),"))
            #expect(scratch.contains("name: \"Kit Core Allocations\","))
            #expect(scratch.contains(".product(name: \"Kit\", package: \"kit\"),"))
            #expect(scratch.contains(".product(name: \"Apple Darwin Memory\", package: \"apple-darwin\", condition: .when(platforms: [.macOS])),"))
        }

        @Test
        func `a target is read where it is declared, not where another target depends on it`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [
                        .target(name: "Over", dependencies: [.target(name: "Kit")]),
                        .target(name: "Kit", path: "Sources/Core", exclude: ["others/big.c", "vendor/"]),
                    ]
                )
                """
            let read = Fleet.Counted.Manifest(manifest)
            #expect(read.libraries.map(\.path) == ["Sources/Core"])
            #expect(read.libraries.map(\.excluded) == [["others/big.c", "vendor"]])
            #expect(read.libraries(exporting: ["Kit"], of: "Kit").map(\.path) == ["Sources/Core"])
            let excluded = ["Sources/Core/others/big.c", "Sources/Core/vendor/a/b.c", "Sources/Core/shim.c", "Sources/Core/vendors.c", "Sources/Core/vendor/A.swift"]
                .filter { path in read.libraries.contains { library in Git.Path(rawValue: path).map(library.excludes) == true } }
            #expect(excluded == ["Sources/Core/others/big.c", "Sources/Core/vendor/a/b.c"])
        }

        @Test
        func `a setting built in a loop over macros is not copied into the scratch package, and a literal one is`() {
            let manifest = #"""
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [.target(name: "Kit")]
                )
                for target in package.targets {
                    target.swiftSettings = macros.map { name, value in
                        .enableExperimentalFeature("AvailabilityMacro=\(name): \(value)")
                    } + [.enableUpcomingFeature("ExistentialAny")]
                }
                """#
            #expect(Fleet.Counted.Manifest(manifest).libraries.map(\.settings) == [[#".enableUpcomingFeature("ExistentialAny")"#]])
        }

        @Test
        func `a setting that a target takes through a variable of the manifest is copied into the scratch package`() {
            let manifest = #"""
                var settings: [SwiftSetting] = []
                settings += [.enableExperimentalFeature("BuiltinModule")]
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [.target(name: "Kit", swiftSettings: settings)]
                )
                """#
            #expect(Fleet.Counted.Manifest(manifest).libraries.map(\.settings) == [[#".enableExperimentalFeature("BuiltinModule")"#]])
        }

        @Test
        func `the cause of a failed build is its first compiler error`() {
            let lines = ["error: 'kit': Invalid manifest", "/kit/Package.swift:27:65: error: cannot find 'name' in scope"]
            #expect(Fleet.Counted.Outcome.cause(lines) == lines[1])
            #expect(Fleet.Counted.Outcome.cause(["error: no network"]) == "error: no network")
        }

        @Test
        func `a library in the Test Support role is not counted`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [
                        .library(name: "Kit", targets: ["Kit"]),
                        .library(name: "Kit Test Support", targets: ["Kit Test Support"]),
                    ],
                    targets: [
                        .target(name: "Kit"),
                        .target(name: "Kit Test Support", path: "Tests/Kit Test Support"),
                    ]
                )
                """
            #expect(Fleet.Counted.Manifest(manifest).libraries.map(\.target) == ["Kit"])
        }

        static let generic = """
            public enum Either<Left, Right> {
                case left(Left)
                case right(Right)
            }

            extension Either {
                public var isLeft: Bool { true }
                public func swapped() -> Either<Right, Left> { fatalError() }
            }

            extension Either where Left: BinaryInteger {
                public func sum() -> Left { 0 }
            }

            extension Collection where Element == UInt8 {
                public func checksum() -> UInt8 { 0 }
            }

            extension Swift.Array {
                public enum Builder {
                    public static func buildBlock() -> [Element] { [] }
                }
            }

            public struct Transform<Source, Failure: Swift::Error> {
                public init(_ body: @escaping (consuming Source) throws(Failure) -> Source) {}
                public func apply(_ source: consuming Source) throws(Failure) -> Source { source }
            }

            public func first<C: Collection>(of collection: C) -> C.Element? { nil }

            public func pick<T: StringProtocol, U>(_ text: T, or other: U) -> U where U: FloatingPoint { other }

            public func shaped<T: Kit.Shape>(_ value: T) -> Int { 0 }
            """

        @Test
        func `the compiler's errors are read through its color codes`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let line = suite.owners.first { $0.value == plan.calls.first?.test }?.key ?? 0
            let place = "\u{1B}[1m/x/Tests/Kit Allocations/Kit Allocations.swift:\(line):62: \u{1B}[0m"
            let message = "\u{1B}[0;1;31merror: \u{1B}[0m\u{1B}[1mgeneric parameter 'Element' could not be inferred\n"
            let output = place + message + "error: Build failed\n"
            let outcome = Fleet.Counted.Outcome.build(output, file: File.Path.Component(unchecked: "Kit Allocations.swift"), suite: suite)
            #expect(outcome.failed == [plan.calls.first?.test ?? ""])
            #expect(outcome.messages[plan.calls.first?.test ?? ""] == "generic parameter 'Element' could not be inferred")
            #expect(
                Fleet.Counted.Outcome.errors(output) == [
                    "/x/Tests/Kit Allocations/Kit Allocations.swift:\(line):62: error: generic parameter 'Element' could not be inferred"
                ]
            )
            #expect(Fleet.Counted.Outcome.errors("Building for production...\nsomething went wrong\n") == ["Building for production...", "something went wrong"])
        }

        @Test
        func `a name that swift-testing has too is bound to the package's, from a file that does not import Testing`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let first = Fleet.Counted.Suite(module: "Kit", imports: ["Low"], plan: plan)
            let test = plan.calls.first?.test ?? ""
            let line = first.owners.first { $0.value == test }?.key ?? 0
            let output = "/x/Tests/Kit Allocations/Kit Allocations.swift:\(line):20: error: 'Test' is ambiguous for type lookup in this context\n"
            let outcome = Fleet.Counted.Outcome.build(output, file: File.Path.Component(unchecked: "Kit Allocations.swift"), suite: first)
            #expect(outcome.ambiguous == ["Test"])

            let again = Fleet.Counted.Suite(module: "Kit", imports: ["Low"], plan: plan, shadowed: ["Test"])
            #expect(again.text.contains("private typealias Test = Counted_Test"))
            #expect(!first.text.contains("Counted_Test"))
            let names = Fleet.Counted.Suite.names(["Test"], module: "Kit", imports: ["Low", "Testing"])
            #expect(names.contains("typealias Counted_Test = Test\n"))
            #expect(Fleet.Counted.Suite.names(["Test"], module: "Kit", imports: ["Test"]).contains("typealias Counted_Test = Test::Test\n"))
            #expect(names.contains("import Low") && !names.contains("import Testing"))
            #expect(Fleet.Counted.Outcome.unnamed("/x/Tests/Kit Allocations/Names.swift:4:30: error: cannot find type 'Test' in scope", test: "Kit Allocations"))
            #expect(!Fleet.Counted.Outcome.unnamed(output, test: "Kit Allocations"))
        }

        @Test
        func `a nested type named Type is reached through an alias, which the compiler does not read as a metatype`() {
            let source = """
                public enum Input { public enum `Type` {} }
                extension Input.`Type` { public struct Mark { public init() {}; public func size() -> Int { 1 } } }
                """
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: Source::Source.Swift.types(in: source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            #expect(suite.text.contains("private typealias Counted_Type1 = Input.`Type`\n"))
            #expect(suite.text.contains("= Counted_Type1.Mark()"))
            #expect(!suite.text.contains("= Input.`Type`.Mark()"))
        }

        @Test
        func `a mutating call and an inout argument use a variable copy made before the count`() {
            let source = """
                public struct Counter: Hashable {
                    public init(start: Int) {}
                    public mutating func bump() -> Int { 0 }
                    public consuming func finish() -> Int { 0 }
                    public static func run(_ value: inout Int) -> Int { 0 }
                    public func hash(into hasher: inout Hasher) {}
                    public func withLock(_ body: (inout Int) -> Int) -> Int { 0 }
                }
                public struct Unique: ~Copyable {
                    public consuming func close() -> Int { 0 }
                }
                """
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), vocabulary: .fleet)
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let refused = Dictionary(uniqueKeysWithValues: plan.refusals.map { ($0.declaration, $0.reason) })
            #expect(calls["Counter.bump()"]?.expression == "copy.bump()")
            #expect(calls["Counter.bump()"]?.setup.first?.hasPrefix("var copy = Self.value") == true)
            #expect(calls["Counter.finish()"]?.expression == "copy.finish()")
            #expect(calls["Counter.run(_:)"]?.expression == "Counter.run(&argument1)")
            #expect(calls["Counter.run(_:)"]?.setup.first?.hasPrefix("var argument1 = Self.value") == true)
            #expect(calls["Counter.hash(into:)"]?.expression.hasSuffix(".hash(into: &argument1)") == true)
            #expect(plan.values.contains { $0.type == "Hasher" && $0.expression == "Swift.Hasher()" })
            #expect(calls["Counter.withLock(_:)"]?.expression.hasSuffix(".withLock({ _ in Self.value1 })") == true)
            #expect(refused["Unique.close()"] == "consumes a noncopyable value, which a count cannot call twice")
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let test = calls["Counter.bump()"]?.test ?? ""
            let line = suite.text.split(separator: "\n", omittingEmptySubsequences: false).firstIndex { $0.contains("var copy = Self.value") }
            #expect(line.map { suite.owners[$0 + 1] } == test)
        }

        private static func calls(_ source: String) -> [String: String] {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: Source::Source.Swift.types(in: source), vocabulary: .fleet)
            return Dictionary(plan.calls.map { ($0.declaration, $0.expression) }) { first, _ in first }
        }

        @Test
        func `a type of the package's Test Support target conforms, and its module is imported`() {
            let source = """
                public protocol Feed {}
                public func read<Input: Feed>(_ input: Input) -> Int { 0 }
                """
            var types = Source::Source.Swift.types(in: source)
            types.merge(.known(in: "public struct Sample: Feed { public init() {} }", module: "Kit_Test_Support"))
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: types, vocabulary: .fleet)
            #expect(plan.calls.map(\.declaration) == ["read(_:)"])
            #expect(plan.imports == ["Kit_Test_Support"])
            let manifest = Fleet.Counted.Manifest(
                """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit Test Support", targets: ["Kit Test Support"])],
                    targets: [.target(name: "Kit Test Support", path: "Tests/Support")]
                )
                """
            )
            #expect(manifest.supporting.map(\.path.description) == ["Tests/Support"])
        }

        @Test
        func `a suite imports what its target imports publicly, and its values may be of types that are not Sendable`() {
            let source = """
                public import Foundation
                @_exported import Kit_Core
                internal import Darwin
                import struct Swift.Int
                extension Foundation.TimeInterval { public static var minute: Foundation.TimeInterval { 60 } }
                """
            #expect(Source::Source.Swift.imports(in: source) == ["Foundation", "Kit_Core"])
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: "public func top(_ flag: Bool) -> Int { 0 }"), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: ["Foundation"], plan: plan)
            #expect(suite.text.contains("    import Foundation\n"))
            #expect(suite.text.contains("nonisolated(unsafe) private static let value1: Swift.Bool = true"))
        }

        @Test
        func `a suite imports under canImport what its target imports inside an #if block`() {
            let source = """
                #if Kit_Dates
                    public import Dates
                    internal import Hidden
                    #if os(Linux)
                        @_exported import Kit_Linux
                    #endif
                #endif
                public import Foundation
                """
            #expect(Source::Source.Swift.imports(in: source) == ["Foundation"])
            #expect(Source::Source.Swift.guarded(in: source) == ["Dates", "Kit_Linux"])
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: "public func top(_ flag: Bool) -> Int { 0 }"), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: ["Foundation"], guarded: ["Dates", "Foundation"], plan: plan)
            #expect(suite.text.contains("    #if canImport(Dates)\n        import Dates\n    #endif\n"))
            #expect(!suite.text.contains("canImport(Foundation)"))
        }

        @Test
        func `a scratch test target takes the products of the package that its hand-written files import`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [
                        .library(name: "Kit", targets: ["Kit"]),
                        .library(name: "Kit Standard Library Integration", targets: ["Kit Standard Library Integration"]),
                    ],
                    targets: [
                        .target(name: "Kit"),
                        .target(name: "Kit Standard Library Integration"),
                    ]
                )
                """
            let written = """
                #if (os(macOS) || os(Linux)) && !DEBUG
                    import Kit_Standard_Library_Integration
                    internal import Testing
                #endif
                """
            #expect(Source::Source.Swift.written(in: written) == ["Kit_Standard_Library_Integration", "Testing"])
            let libraries = Fleet.Counted.Manifest(manifest).libraries
            let products = Fleet.Counted.Scratch.products(libraries, imported: ["Kit": Swift.Set(Source::Source.Swift.written(in: written))])
            #expect(products == ["Kit": ["Kit Standard Library Integration"]])
            let scratch = Fleet.Counted.Scratch.manifest(package: "kit", libraries: libraries, products: products)
            let line = ".product(name: \"Kit Standard Library Integration\", package: \"kit\"),"
            #expect(scratch.ranges(of: line).count == 2)
        }

        @Test
        func `a hand-written file the compiler refuses is named, so its target's generated calls still count`() {
            let output = """
                /x/allocations/Tests/Kit Allocations/Written/Written Allocations+Codable Tests.swift:5:12: error: no such module 'Kit_Other'
                /x/allocations/Tests/Kit Allocations/Kit Allocations.swift:40:12: warning: unused
                """
            #expect(
                Fleet.Counted.Outcome.written(output, test: "Kit Allocations")
                    == "Tests/Allocations/Kit/Allocations+Codable Tests.swift:5:12: error: no such module 'Kit_Other'"
            )
            #expect(Fleet.Counted.Outcome.written(output, test: "Kit Core Allocations") == nil)
        }

        @Test
        func `a call refused for a generic parameter the compiler could not infer is counted by hand`() {
            let unbound = Source::Source.Swift.Plan.Refusal.reason(refused: "generic parameter 'Tag' could not be inferred")
            #expect(unbound == Source::Source.Swift.Plan.Refusal.unbound)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: unbound) == .hand)
            #expect(Source::Source.Swift.Plan.Refusal.reason(refused: "cannot find 'Kit' in scope") == Source::Source.Swift.Plan.Refusal.refused)
            #expect(Source::Source.Swift.Plan.Refusal.reason(refused: nil) == Source::Source.Swift.Plan.Refusal.refused)
        }

        @Test
        func `the calls hand-written counted calls name are read from their record lines`() {
            let text = """
                extension Allocations {
                    @Test func `a`() { Self.record("Kit.run(_:)", expected: 0) { Benchmark.consume(1) } }
                    @Test func `b`() { Self.record("Kit.size", expected: 1) { Benchmark.consume(2) } }
                }
                """
            #expect(Fleet.Counted.Records(in: [text]).names == ["Kit.run(_:)", "Kit.size"])
        }

        @Test
        func `a record name written as two literals joined by plus is one name`() {
            let text = """
                Self.record(
                    "Kit.matrix(a: Int, "
                        + "b: Int)",
                    expected: 0
                ) {}
                """
            #expect(Fleet.Counted.Records(in: [text]).names == ["Kit.matrix(a: Int, b: Int)"])
        }

        @Test
        func `the record of another receiver is no counted call`() {
            let text = """
                extension Allocations {
                    @Test func `a`() {
                        Issue.record("decoding failed")
                        Testing::Issue.record("the service did not fail")
                        timing.record("blur", seconds: 1)
                        Allocations.record("Kit.run(_:)", expected: 0) {}
                        record("Kit.size", expected: 1) {}
                    }
                }
                """
            #expect(Fleet.Counted.Records(in: [text]).names == ["Kit.run(_:)", "Kit.size"])
        }

        @Test
        func `a record line wrapped after its parenthesis still names its call`() {
            let text = """
                extension Allocations {
                    @Test func `a`() {
                        Self.record(
                            "Kit.Request.init(width:height:)",
                            expected: 7
                        ) { Benchmark.consume(1) }
                    }
                    @Test func `b`() { Self.record( "Kit.size", expected: 1) { Benchmark.consume(2) } }
                    func record(_ call: String) {}
                }
                """
            #expect(Fleet.Counted.Records(in: [text]).names == ["Kit.Request.init(width:height:)", "Kit.size"])
        }

        @Test
        func `a declaration under hasFeature is decided by the compiler of the count, and Embedded is left out`() {
            let source = """
                extension Kit {
                    #if hasFeature(VariadicEnum)
                        public func variadic() -> Int { 0 }
                    #endif
                    #if hasFeature(Embedded)
                        public func embedded() -> Int { 0 }
                    #endif
                }
                """
            let declarations = Source::Source.Swift.declarations(in: source)
            #expect(declarations.map(\.spelled) == ["Kit.variadic()"])
            #expect(declarations.first?.condition == "(hasFeature(VariadicEnum))")
            let decided = ["(hasFeature(VariadicEnum))": false]
            #expect(Fleet.Counted.Platform.absent(declarations, decided: decided) == ["Kit.variadic()"])
        }

        @Test
        func `an absent overload is named by its signature, as its count names it`() {
            let source = """
                extension Kit {
                    #if hasFeature(VariadicEnum)
                        public static func pick(_ value: Int, _ other: Int) -> Int { 0 }
                        public static func pick(_ value: String, _ other: Int) -> Int { 0 }
                        public func single() -> Int { 0 }
                    #endif
                }
                """
            let declarations = Source::Source.Swift.declarations(in: source)
            let decided = ["(hasFeature(VariadicEnum))": false]
            #expect(
                Fleet.Counted.Platform.absent(entries: declarations, decided: decided)
                    == ["Kit.pick(_: Int, _: Int)", "Kit.pick(_: String, _: Int)", "Kit.single()"]
            )
        }

        @Test
        func `a hand-written file is copied under a name no generated file has, with its folders in the name`() {
            let generated = Fleet.Counted.Scratch.test("Kit") + ".swift"
            #expect(Fleet.Counted.Scratch.written(generated) == "Written/Written Kit Allocations.swift")
            #expect(Fleet.Counted.Scratch.written("Parse/Platform.swift") == "Written/Parse/Written Parse Platform.swift")
        }

        @Test
        func `a record names a declaration whose twin is under a disabled trait`() {
            let source = """
                #if Tagged
                    extension Kit {
                        public typealias Index = Tagged
                        public func distance(from start: Index) -> Int { 0 }
                    }
                #endif
                #if !Tagged
                    extension Kit {
                        public typealias Index = Ordinal
                        public func distance(from start: Index) -> Int { 0 }
                        public func only() -> Int { 0 }
                    }
                #endif
                """
            let declarations = Source::Source.Swift.declarations(in: source, traits: ["Tagged"], flags: .accepted)
            #expect(Source::Source.Swift.entries(recorded: ["Kit.distance(from:)"], in: declarations) == ["Kit.distance(from:)": "Kit.distance(from:)"])
            let plan = Source::Source.Swift.plan(declarations, vocabulary: .fleet)
            #expect(plan.calls.map(\.declaration) + plan.refusals.map(\.declaration) == ["Kit.distance(from:)"])
            #expect(
                Fleet.Counted.Platform.absent(entries: declarations, decided: ["(true)": true, "(!true)": false])
                    == ["Kit.only()"]
            )
        }

        @Test
        func `a declaration under a custom compilation condition is absent when the compiler says it does not hold`() {
            let source = """
                extension Kit {
                    #if SHADER
                        public func shaded() -> Int { 0 }
                    #endif
                    public func everywhere() -> Int { 0 }
                }
                """
            let declarations = Source::Source.Swift.declarations(in: source, flags: .accepted)
            #expect(declarations.first?.condition == "(SHADER)")
            #expect(Fleet.Counted.Platform.absent(entries: declarations, decided: ["(SHADER)": false]) == ["Kit.shaded()"])
        }

        @Test
        func `a call written over several lines keeps every later line with its own call`() {
            let source = """
                extension Kit {
                    public static func first(_ token: Token) -> Int { 0 }
                    public static func second() -> Int { 0 }
                }
                """
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: .init(values: ["Token": "Token(\n1,\n2\n)"]), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let lines = suite.text.split(separator: "\n", omittingEmptySubsequences: false)
            let place = lines.firstIndex { $0.contains("consume(Kit.second())") }.map { $0 + 1 }
            #expect(plan.calls.count == 2)
            #expect(suite.text.contains("Token(\n1,"))
            #expect(place.flatMap { suite.owners[$0] } == plan.calls.last?.test)
        }

        @Test
        func `a declaration whose every condition is false is absent, one with no answer is not`() {
            let source = """
                #if canImport(SwiftUI)
                    extension Kit {
                        public func view() -> Int { 0 }
                        public func both() -> Int { 0 }
                    }
                #else
                    extension Kit { public func both() -> Int { 0 } }
                #endif
                #if os(Windows)
                    extension Kit { public func windows() -> Int { 0 } }
                #endif
                """
            let declarations = Source::Source.Swift.declarations(in: source)
            let conditions = Set(declarations.compactMap(\.condition)).sorted()
            #expect(conditions == ["!(canImport(SwiftUI))", "(canImport(SwiftUI))", "(os(Windows))"])
            let probe = Fleet.Counted.Platform.probe(conditions, module: "Kit")
            #expect(probe.contains("#if (canImport(SwiftUI))\n            print(\"platform\\t1\\ttrue\\tKit\")"))
            let output = "platform\t0\ttrue\tKit\nplatform\t1\tfalse\tKit\nplatform\t2\tfalse\tOther\n"
            let decided = Fleet.Counted.Platform.decided(output, conditions: conditions, module: "Kit")
            #expect(decided == ["!(canImport(SwiftUI))": true, "(canImport(SwiftUI))": false])
            #expect(Fleet.Counted.Platform.absent(declarations, decided: decided) == ["Kit.view()"])
        }

        @Test
        func `the warnings of a typecheck decide the platform conditions`() {
            let conditions = ["(os(Linux))", "(canImport(SwiftUI))"]
            let file = Fleet.Counted.Platform.warnings(conditions, module: "Kit")
            #expect(file.contains("#if (os(Linux))\n#warning(\"platform\\t0\\ttrue\\tKit\")\n#else\n"))
            let output = """
                Platform.swift:2:10: warning: platform\t0\ttrue\tKit
                   |          `- warning: platform\t0\ttrue\tKit
                Platform.swift:9:10: warning: platform\t1\tfalse\tKit
                """
            let decided = Fleet.Counted.Platform.decided(output, conditions: conditions, module: "Kit")
            #expect(decided == ["(os(Linux))": true, "(canImport(SwiftUI))": false])
        }

        @Test
        func `a suite writes every standard name as Swift.<name>, so a String of the counted module does not shadow it`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let template = suite.text.split(separator: "\n").filter { !$0.contains("///") && !$0.contains("static let value") }
            for line in template {
                for name in ["String", "UInt", "Void", "print("] {
                    for range in line.ranges(of: name) where range.lowerBound > line.startIndex {
                        let before = line[line.index(before: range.lowerBound)]
                        #expect(before == "." || before.isLetter, "\(line)")
                    }
                }
            }
            #expect(Source::Source.Swift.qualified("[String: Int]") == "[Swift.String: Swift.Int]")
            #expect(Source::Source.Swift.qualified("Kit.String") == "Kit.String")
            #expect(Source::Source.Swift.qualified("Swift.Array<Kit.Box>?") == "Swift.Array<Kit.Box>?")
            #expect(Source::Source.Swift.qualified("Error::Kit") == "Error::Kit")
            #expect(Source::Source.Swift.qualified("(label: Int, Bool)") == "(label: Swift.Int, Swift.Bool)")
        }

        @Test
        func `an error in another package's checkout names that package, and one in the counted package's own does not`() {
            let output = """
                /w/build/allocations/.build/checkouts/picture/Sources/Picture/A.swift:3:1: error: cannot find 'x'
                /w/build/allocations/.build/checkouts/particles/Sources/Particles/B.swift:9:2: error: no member 'y'
                /w/build/allocations/.build/checkouts/Picture/Sources/Picture/C.swift:1:1: warning: unused
                """
            #expect(Fleet.Counted.Outcome.dependencies(output, package: "particles") == ["picture"])
            #expect(Fleet.Counted.Outcome.dependencies("/x/checkouts/kit/A.swift:1:1: error: no\n", package: "kit").isEmpty)
        }

        @Test
        func `the scratch package enables every trait the package declares, and takes its targets' Swift settings`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    traits: [
                        .trait(name: "Token", description: "Tokens"),
                        "Parser",
                        .default(enabledTraits: []),
                    ],
                    dependencies: [
                        .package(url: "https://github.com/rule-codes/memory", branch: "main", traits: ["Cursor"]),
                    ],
                    targets: [
                        .target(name: "Kit", swiftSettings: [.define("KIT"), .unsafeFlags(["-Onone"])]),
                    ]
                )

                for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
                    target.swiftSettings =
                        (target.swiftSettings ?? []) + [
                            .strictMemorySafety(),
                            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                            .enableUpcomingFeature("MemberImportVisibility"),
                            .enableExperimentalFeature("Lifetimes"),
                            .treatAllWarnings(as: .error),
                        ]
                }
                """
            let read = Fleet.Counted.Manifest(manifest)
            #expect(read.traits == ["Token", "Parser"])
            let libraries = read.libraries
            #expect(
                libraries.first?.settings == [
                    ".enableUpcomingFeature(\"NonisolatedNonsendingByDefault\")",
                    ".enableExperimentalFeature(\"Lifetimes\")", ".define(\"KIT\")",
                ]
            )
            let scratch = Fleet.Counted.Scratch.manifest(package: "kit", libraries: libraries, traits: read.traits)
            #expect(scratch.contains(".package(url: \"https://github.com/rule-codes/kit\", branch: \"main\", traits: [\"Token\", \"Parser\"]),"))
            #expect(scratch.contains(".package(url: \"https://github.com/rule-codes/benchmark\", branch: \"main\"),"))
            #expect(scratch.contains("            swiftSettings: [\n                .enableUpcomingFeature(\"NonisolatedNonsendingByDefault\"),\n"))
            #expect(!scratch.contains("strictMemorySafety"))
            #expect(scratch.contains("                .define(\"KIT\"),\n            ],\n        ),"))
            #expect(!scratch.contains("treatAllWarnings"))
            #expect(!scratch.contains("unsafeFlags"))
            #expect(!scratch.contains("MemberImportVisibility"))
        }

        @Test
        func `a Swift setting under a trait's condition is taken without the condition`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    traits: [.trait(name: "Translating")],
                    targets: [
                        .target(
                            name: "Kit",
                            swiftSettings: [
                                .define("TRANSLATING", .when(traits: ["Translating"])),
                                .define("APPLE", .when(platforms: [.macOS], traits: ["Translating"])),
                            ]
                        ),
                    ]
                )
                """
            #expect(
                Fleet.Counted.Manifest(manifest).libraries.first?.settings == [
                    ".define(\"TRANSLATING\")", ".define(\"APPLE\", .when(platforms: [.macOS]))",
                ]
            )
        }

        @Test
        func `a declaration under a trait's condition is present with the trait enabled, and one under its negation absent`() {
            let source = """
                #if Token
                    extension Kit { public func token() -> Int { 0 } }
                #else
                    extension Kit { public func plain() -> Int { 0 } }
                #endif
                #if Token && os(Linux)
                    extension Kit { public func linux() -> Int { 0 } }
                #endif
                #if DEBUG
                    extension Kit { public func debug() -> Int { 0 } }
                #endif
                """
            let read = Source::Source.Swift.declarations(in: source, traits: ["Token"])
            let conditions = Dictionary(read.map { ($0.spelled, $0.condition) }, uniquingKeysWith: { first, _ in first })
            #expect(conditions["Kit.token()"] == "(true)")
            #expect(conditions["Kit.plain()"] == "!(true)")
            #expect(conditions["Kit.linux()"] == "(true && os(Linux))")
            #expect(conditions["Kit.debug()"] == .some(nil))
            let decided = ["(true)": true, "!(true)": false, "(true && os(Linux))": true]
            #expect(Fleet.Counted.Platform.absent(read, decided: decided) == ["Kit.plain()"])
            #expect(Source::Source.Swift.declarations(in: source).allSatisfy { $0.condition == nil })
        }

        @Test
        func `a hand-written call can count an async body, which runs on the counting thread`() {
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: Source::Source.Swift.plan([], vocabulary: .fleet))
            #expect(suite.text.contains("static func record(_ call: Swift.String, expected: Swift.UInt, _ body: () async -> Swift.Void) {"))
            #expect(suite.text.contains("static func amounts(_ call: Swift.String, _ body: () async -> Swift.Void) -> Amounts {"))
            #expect(suite.text.contains("return Self.amounts(call, { scheduled = Driver.run(isDeep: isDeep, body) }, idle: { _ = Driver.run(isDeep: isDeep) {} }, besides: { scheduled })"))
            #expect(suite.text.contains("@inline(never)\n            static func run(isDeep: Swift.Bool, _ body: () async -> Swift.Void) -> Swift.UInt {"))
            #expect(suite.text.contains("if isScheduling { scheduled += 1 }"))
            #expect(suite.text.contains("@_silgen_name(\"$ss11ExecutorJobV4kindAB4KindVvg\")"))
            #expect(!suite.text.contains("@_spi"))
            #expect(suite.text.contains("final class Driver: TaskExecutor, @unchecked Swift.Sendable {"))
            #expect(!suite.text.contains("import Synchronization"))
        }

        @Test
        func `a type a module nests in another module's type is written with the module`() {
            let source = """
                extension Bool {
                    public struct Cell {
                        public typealias Value = Bool
                        public init(_ value: Value) {}
                        public func read() -> Value { true }
                    }
                }
                public struct Kit { public struct Cell { public init() {} } }
                """
            let types = Source::Source.Swift.types(in: source)
            let declarations = Source::Source.Swift.declarations(in: source)
            let selected = types.selected(among: declarations)
            #expect(selected == ["Bool.Cell"])
            let plan = Source::Source.Swift.plan(declarations, types: types, vocabulary: .fleet)
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan, selected: selected)
            #expect(suite.text.contains("Bool.Kit::Cell("))
            #expect(!suite.text.contains("consume(Bool.Cell("))
        }

        @Test func `a clock, an async sequence and a value only a throwing initializer makes are given`() {
            let source = """
                public struct Token {
                    public init(name: String) throws(Failure) {}
                }
                public struct Kit {
                    public static func timed(clock: some Clock<Duration>) -> Int { 0 }
                    public static func read<S: AsyncSequence & Sendable>(_ sequence: S) -> Int where S.Element == [UInt8], S.Failure == Never { 0 }
                    public static func failing<S: AsyncSequence & Sendable>(_ sequence: S) -> Int where S.Element == [UInt8], S.Failure == Failure { 0 }
                    public static func basic(_ token: Token) -> Int { 0 }
                }
                public struct Failure: Error {}
                """
            let types = Source::Source.Swift.types(in: source)
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: types, vocabulary: .fleet)
            let expressions = plan.values.map(\.expression)
            #expect(plan.calls.filter { $0.declaration.hasPrefix("Kit.") }.count == 4, "\(plan.refusals.map(\.reason))")
            #expect(expressions.contains("Swift.ContinuousClock()"), "\(expressions)")
            #expect(!expressions.contains { $0.contains("AsyncStream<") }, "\(expressions)")
            #expect(expressions.count { $0.hasPrefix("Counted_Sequence<") && $0.hasSuffix(">()") } == 2, "\(expressions)")
            #expect(expressions.contains { $0.hasPrefix("try! Token(name: Self.") }, "\(expressions)")
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            #expect(suite.text.contains("private struct Counted_Sequence<"))
        }

        @Test func `a target whose module a product's target exports is counted through that product`() {
            let manifest = Fleet.Counted.Manifest(
                """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [
                        .target(name: "Kit", dependencies: ["Kit Contracts 1"]),
                        .target(name: "Kit Contracts 1", path: "Contracts", swiftSettings: [.enableUpcomingFeature("X")]),
                        .target(name: "Kit Hidden"),
                    ]
                )
                """
            )
            let exported = Source::Source.Swift.exported(in: "@_exported public import Kit_Contracts_1\n@_exported import Other\npublic import Kit_Hidden\n")
            #expect(exported == ["Kit_Contracts_1", "Other"])
            let libraries = manifest.libraries(exporting: exported, of: "Kit")
            #expect(libraries == [.init(product: "Kit", target: "Kit Contracts 1", path: "Contracts", settings: [".enableUpcomingFeature(\"X\")"])])
        }

        @Test func `a module a hand-written file imports from a dependency is a product of the scratch test target`() {
            let manifest = Fleet.Counted.Manifest(
                """
                let package = Package(name: "kit", dependencies: [.package(url: "https://github.com/x/types.git", branch: "main")])
                """
            )
            #expect(manifest.locations == ["types": "https://github.com/x/types.git"])
            let text = Fleet.Counted.Scratch.manifest(
                package: "kit",
                libraries: [.init(product: "Kit", target: "Kit", path: "Sources/Kit", settings: [])],
                foreign: ["Kit": [(product: "Types", location: "https://github.com/x/types")]]
            )
            #expect(text.contains(".package(url: \"https://github.com/x/types\", branch: \"main\"),"))
            #expect(text.contains(".product(name: \"Types\", package: \"types\"),"))
        }
    }
#endif
