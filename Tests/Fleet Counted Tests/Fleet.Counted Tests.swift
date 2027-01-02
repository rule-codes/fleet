#if Command
    import Source
    import Source_Swift
    import File_System
    import Git
    import Package
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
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

        private static func calls(_ source: String) -> [String: String] {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: source), types: Source::Source.Swift.types(in: source), vocabulary: .fleet)
            return Dictionary(plan.calls.map { ($0.declaration, $0.expression) }) { first, _ in first }
        }

        @Test
        func `a call that does not return within the limit ends the run, and its timed-out line names it`() {
            let plan = Source::Source.Swift.plan(Source::Source.Swift.declarations(in: Self.source), vocabulary: .fleet)
            let suite = Benchmark.Suite(module: "Kit", imports: [], plan: plan, limit: 5)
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
            let outcome = Benchmark.Suite.Outcome.run(output, file: "Kit Allocations.swift", suite: suite)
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
            #expect(scratch.contains(".product(name: \"Kernel Memory Allocation\", package: \"kernel\"),"))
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
            let suite = Benchmark.Suite(module: "Kit", imports: ["Foundation"], plan: plan)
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
            let suite = Benchmark.Suite(module: "Kit", imports: ["Foundation"], guarded: ["Dates", "Foundation"], plan: plan)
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
        func `a call refused for a generic parameter the compiler could not infer is counted by hand`() {
            let unbound = Source::Source.Swift.Plan.Refusal.reason(refused: "generic parameter 'Tag' could not be inferred")
            #expect(unbound == Source::Source.Swift.Plan.Refusal.unbound)
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: unbound) == .hand)
            #expect(Source::Source.Swift.Plan.Refusal.reason(refused: "cannot find 'Kit' in scope") == Source::Source.Swift.Plan.Refusal.refused)
            #expect(Source::Source.Swift.Plan.Refusal.reason(refused: nil) == Source::Source.Swift.Plan.Refusal.refused)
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
            #expect(Benchmark.Suite.Platform.absent(read, decided: decided) == ["Kit.plain()"])
            #expect(Source::Source.Swift.declarations(in: source).allSatisfy { $0.condition == nil })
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
