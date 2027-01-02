#if Command
    #if os(Linux)
        import Fleet_Command_Test_Support
        import Compiler
        import Compiler_Symbol
        import JSON
        import Path
        import Fleet
        import Compiler_Symbol_Index
        import Fleet_Required
        import Standard_Library_Extensions_Test_Support
        import Fleet_Test_Support
        import Testing

        @testable import Fleet_Command

        @Suite(.instance) struct `Fleet.Application.Test.Required Tests` {
            static let manifest = """
                import PackageDescription
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests")]
                )
                """

            static func report(
                _ name: Swift.String,
                sources: [Swift.String: Swift.String],
                tests: [Swift.String: Swift.String],
                isProduct: Swift.Bool = false
            ) async throws -> Fleet.Required.Report {
                let parent = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/required tests"
                let root = "\(parent)/\(name)"
                Fleet.Application.Sweep.remove(root)
                for directory in ["Sources/Kit", "Tests/Kit Tests", ".build/out", "graph"] { try Fleet.Application.Compose.make("\(root)/\(directory)") }
                try Fleet.Application.Compose.write(manifest, at: "\(root)/Package.swift")
                let library = sources.map { (file: "\(root)/Sources/Kit/\($0.key).swift", text: $0.value) }
                let suites = tests.map { (file: "\(root)/Tests/Kit Tests/\($0.key).swift", text: $0.value) }
                for (file, text) in library + suites { try Fleet.Application.Compose.write(text, at: file) }
                let shared = ["swiftc", "-parse-as-library", "-index-store-path", "\(root)/.build/out", "-I", root]
                let steps = [
                    shared + [
                        "-package-name", "kit", "-module-name", "Kit", "-emit-module", "-emit-module-path", "\(root)/Kit.swiftmodule", "-emit-library", "-o",
                        "\(root)/libKit.so", "-emit-symbol-graph", "-emit-symbol-graph-dir", "\(root)/graph", "-symbol-graph-minimum-access-level", "package",
                    ] + library.map(\.file),
                    shared + ["-module-name", "Kit_Tests", "-emit-library", "-o", "\(root)/Tests.so"] + suites.map(\.file),
                ]
                for step in steps {
                    let output = try await Fleet.Application.Sweep.Lint.run(step)
                    try #require(output.code == 0, "\(output.err)")
                }
                let graphs = try Fleet.Application.Unused.graphs(in: "\(root)/graph")
                return try await Fleet.Application.Test.Required(root: root, json: false).compared(graphs, isProduct: isProduct)
            }

            static func lines(_ report: Fleet.Required.Report) -> Swift.Set<Swift.String> {
                Swift.Set(
                    report.obligations.map { obligation in
                        let state =
                            switch obligation.state {
                            case .met(let test): "met by \(test.name)"
                            case .elsewhere(let test): "elsewhere in \(test.file)"
                            case .unmet: "unmet"
                            }
                        return "\(obligation.declaration), \(obligation.kind.spelled): \(state)"
                    }
                )
            }

            @Test(.hang) func `members of a generic type, overloads and a hand-written witness are each matched by what a test refers to`() async throws {
                let report = try await Self.report(
                    "generic",
                    sources: [
                        "Box": """
                        public struct Box<Value> {
                            public let value: Value
                            public init(value: Value) { self.value = value }
                            public func map<New>(_ change: (Value) -> New) -> Box<New> { Box<New>(value: change(value)) }
                            public func add(_ other: Int) -> Int { other + 0 }
                            public func add(_ other: String) -> String { other + "" }
                            public func _hidden() -> Int { 0 + 1 }
                            package func inner() -> Int { 0 + 1 }
                        }
                        extension Box: Equatable where Value: Equatable {
                            public static func == (left: Self, right: Self) -> Bool { left.value == right.value }
                        }
                        extension Box: Hashable where Value: Hashable {
                            public func hash(into hasher: inout Hasher) { hasher.combine(value) }
                        }
                        extension Box: Comparable where Value: Comparable {
                            public static func < (left: Self, right: Self) -> Bool { left.value < right.value }
                        }
                        extension Box: ExpressibleByIntegerLiteral where Value == Int {
                            public init(integerLiteral value: Int) { self.init(value: value) }
                        }
                        """,
                        "Box+Text": """
                        extension Box { public var text: String { "\\(value)" } }
                        extension Box where Value == Int { public func only() -> Int { value + 0 } }
                        extension Box where Value == String { public func only() -> Int { 0 + 0 } }
                        """,
                    ],
                    tests: [
                        "Box Tests": """
                        import Kit
                        import Testing

                        enum Laws {
                            static func violation<Value: Hashable>(groups: [[Value]]) -> String? { nil }
                        }

                        @Suite struct `Box Tests` {
                            func made() -> Box<Int> { Box(value: 1).map { $0 + 1 } }
                            @Test func `maps`() { #expect(made().value == 2) }
                            @Test func `adds`() { #expect(Box(value: 1).add(2) == 2) }
                            @Test func `laws`() { #expect(Laws.violation(groups: [[Box(value: 1)]]) == nil) }
                            @Test func `literal`() { let box: Box<Int> = 5; #expect(box.value == 5) }
                            @Test func `text`() { #expect(Box(value: 1).text == "1") }
                            @Test func `apart`() { #expect(1 + 1 == 2) }
                            @Test func `silent`() { _ = Box(value: 1).add("a") }
                        }
                        """
                    ]
                )
                #expect(
                    Self.lines(report) == [
                        "Box.map(_:), example: met by maps", "Box.add(_:), example: met by adds", "Box.add(_:), example: unmet",
                        "Box: Swift.Equatable, law: met by laws", "Box: Swift.Hashable, law: met by laws", "Box: Swift.Comparable, law: unmet",
                        "Box.text, example: elsewhere in Tests/Kit Tests/Box Tests.swift",
                        "Box.only() where Value == Int, example: unmet", "Box.only() where Value == String, example: unmet",
                    ]
                )
                #expect(report.strays.map(\.test.name) == ["apart"])
                #expect(report.obligations.first { $0.declaration == "Box.text" }?.place == "Tests/Kit Tests/Box+Text Tests.swift")
                #expect(report.declarations == (owed: 9, met: 4, elsewhere: 1, unmet: 4))
            }

            @Test(.hang) func `a protocol owes nothing for its requirements and an example for each default`() async throws {
                let report = try await Self.report(
                    "protocol",
                    sources: [
                        "Shape": """
                        public protocol Shape {
                            associatedtype Unit
                            var area: Int { get }
                            func grown(by factor: Int) -> Self
                        }
                        extension Shape { public var twice: Int { area * 2 } }
                        """,
                        "Square": """
                        public struct Square: Shape {
                            public typealias Unit = Int
                            public let side: Int
                            public init(side: Int) { self.side = side }
                            public var area: Int { side * side }
                            public func grown(by factor: Int) -> Self { Self(side: side * factor) }
                        }
                        """,
                    ],
                    tests: [
                        "Shape Tests": """
                        import Kit
                        import Testing

                        enum Laws {
                            static func violation<Value: Shape>(_ shape: Value) -> String? { shape.area < 0 ? "area" : nil }
                        }

                        @Suite struct `Shape Tests` {
                            @Test func `doubles`() { #expect(Square(side: 2).twice == 8) }
                        }
                        """,
                        "Square Tests": """
                        import Kit
                        import Testing

                        @Suite struct `Square Tests` {
                            @Test func `laws`() { #expect(Laws.violation(Square(side: 2)) == nil) }
                        }
                        """,
                        "Other Tests": """
                        import Kit
                        import Testing

                        @Suite struct `Other Tests` {
                            @Test func `area`() { #expect(Square(side: 2).area == 4) }
                        }
                        """,
                    ]
                )
                #expect(
                    Self.lines(report) == [
                        "Shape.twice, example: met by doubles", "Square: Shape, law: met by laws",
                    ]
                )
                #expect(report.strays.map(\.test.name) == ["area"])
                #expect(report.strays.map(\.source) == [nil])
            }

            @Test(.hang) func `refusals, constants, cases and setters each owe their own kind`() async throws {
                let sources = [
                    "Unit": """
                    public enum Unit: String { case metre, foot }
                    public enum Level: Comparable { case low, high }
                    public enum Plain { case one }
                    public struct Name: Hashable { let text: String }
                    extension Name {
                        public func hash(into hasher: inout Hasher) { hasher.combine(text.count) }
                        public static func == (left: Name, right: String) -> Bool { left.text == right }
                    }
                    """,
                    "Reading": """
                    public protocol __Key { static var testValue: Self { get } }
                    public struct Reading: __Key {
                        public enum Error: Swift.Error { case empty, long }
                        public static let zero = Self(raw: 0)
                        public static let testValue = Self(raw: 0)
                        public static let one = Self(raw: 1)
                        public var raw: Int
                        public init(raw: Int) { self.raw = raw }
                        public init?(positive value: Int) { guard value > 0 else { return nil }; raw = value }
                        public init(text: String) throws(Error) {
                            guard !text.isEmpty else { throw .empty }
                            guard text.count < 3 else { throw .long }
                            raw = text.count
                        }
                        public var half: Int { get { raw / 2 } set { raw = newValue * 2 } }
                        public subscript(_ index: Int) -> Int { raw + index }
                    }
                    @resultBuilder public enum List { public static func buildBlock(_ parts: Int...) -> [Int] { parts + [] } }
                    public func list(@List _ make: () -> [Int]) -> [Int] { make() }
                    """,
                ]
                let report = try await Self.report(
                    "kinds",
                    sources: sources,
                    tests: [
                        "Unit Tests": """
                        import Kit
                        import Testing

                        @Suite struct `Unit Tests` {
                            @Test func `cases`() { #expect([Unit.metre, .foot].map(\\.rawValue) == ["metre", "foot"]) }
                            @Test func `low`() { #expect(Level.low == Level.low) }
                        }
                        """,
                        "Reading Tests": """
                        import Kit
                        import Testing

                        @Suite struct `Reading Tests` {
                            @Test func `constants`() { #expect([Reading.zero, .one].map(\\.raw) == [0, 1]) }
                            @Test func `positive`() { #expect(Reading(positive: 2)?.raw == 2) }
                            @Test func `empty`() { #expect(throws: Reading.Error.empty) { try Reading(text: "") } }
                            @Test func `long`() { #expect(Reading.Error.long == Reading.Error.long) }
                            @Test func `half`() { #expect(Reading(raw: 4).half == 2) }
                            @Test func `index`() { #expect(Reading(raw: 4)[1] == 5) }
                            @Test func `builds`() { #expect(list { 1; 2 } == [1, 2]) }
                        }
                        """,
                    ]
                )
                #expect(
                    Self.lines(report) == [
                        "Name: Swift.Hashable, law: unmet", "Name.==(_:_:), example: unmet", "Unit, snapshot: met by cases", "Level, snapshot: unmet",
                        "Reading: one, snapshot: met by constants",
                        "Reading.init(positive:), example: met by positive", "Reading.init(positive:), refusal: unmet",
                        "Reading.init(text:), example: met by empty",
                        "Reading.Error.empty, refusal: met by empty", "Reading.Error.long, refusal: unmet",
                        "Reading.half, example: unmet", "Reading.subscript(_:), example: met by index",
                        "List.buildBlock(_:), example: met by builds",
                    ]
                )
            }

            static func list(_ name: Swift.String, element: Swift.String) -> Swift.String {
                """
                public struct \(name) {
                    var entries: [Int]
                }
                extension \(name): Collection {
                    public var startIndex: Int { entries.startIndex }
                    public var endIndex: Int { entries.endIndex }
                    public var count: Int { entries.count }
                    public subscript(position: Int) -> Int { \(element) }
                    public func index(after i: Int) -> Int { entries.index(after: i) }
                }
                extension \(name): Hashable {
                    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.entries == rhs.entries }
                    public func hash(into hasher: inout Hasher) { hasher.combine(entries) }
                }
                """
            }

            @Test(.hang) func `a conformance handed to the one stored property owes no law, one that offsets does`() async throws {
                let report = try await Self.report(
                    "handed",
                    sources: ["List": Self.list("List", element: "entries[position]"), "Shifted": Self.list("Shifted", element: "entries[position] + 1")],
                    tests: ["List Tests": "import Testing"]
                )
                #expect(Self.lines(report) == ["Shifted: Swift.Collection, law: unmet"])
            }

            @Test(.hang) func `a view owes a snapshot of its whole text, and in a product nothing, while package declarations count there`() async throws {
                let sources = [
                    "Page": """
                    public protocol View { func render() -> String }
                    public enum SQL { public struct Select { public init() {}; public let text = "SELECT" } }
                    public func newest(_ id: Int) -> SQL.Select { SQL.Select() }
                    public struct Page: View {
                        public init() {}
                        public func render() -> String { "<p></p>" }
                    }
                    public struct Row<Content: View>: View {
                        let content: Content
                        public func render() -> String { content.render() }
                    }
                    public func row<Content: View>(_ content: () -> Content) -> Row<Content> where Content: Equatable { Row(content: content()) }
                    package func price(_ cards: Int) -> Int { cards * 2 }
                    """
                ]
                let tests = [
                    "Page Tests": """
                    import Kit
                    import Testing

                    @Suite struct `Page Tests` {
                        @Test(.timeLimit(.minutes(5))) func `part`() { #expect(Page().render().contains("p")) }
                        @Test(.timeLimit(.minutes(5))) func `whole`() { #expect(Page().render() == "<p></p>") }
                    }
                    """
                ]
                let library = try await Self.report("view", sources: sources, tests: tests)
                #expect(
                    Self.lines(library) == [
                        "Page: View, snapshot: met by whole", "Row: View, snapshot: unmet", "row(_:), snapshot: unmet",
                        "newest(_:), snapshot: unmet",
                    ]
                )
                let product = try await Self.report("product", sources: sources, tests: tests, isProduct: true)
                #expect(Self.lines(product) == ["price(_:), example: unmet"])
            }

            @Test
            func `the graphs of a count are those of every Swift library target`() throws {
                let described = """
                    {"targets": [
                        {"type": "library", "module_type": "SwiftTarget", "c99name": "Kit_Test_Support"},
                        {"type": "test", "module_type": "SwiftTarget", "c99name": "Kit_Tests"},
                        {"type": "library", "module_type": "ClangTarget", "c99name": "CKit"},
                        {"type": "executable", "module_type": "SwiftTarget", "c99name": "Kit"}
                    ]}
                    """
                #expect(try Fleet.Application.Test.Required.modules(described: described) == ["Kit_Test_Support"])
            }

            typealias Required = Fleet.Application.Test.Required

            static let package = """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [.target(name: "Kit"), .target(name: "Kit Test Support"), .testTarget(name: "Kit Tests")]
                )

                """

            private static func built(_ origin: Swift.String) async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                let root = stage.root
                let files = [
                    "Package.swift": Self.package,
                    "Sources/Kit/Box.swift": """
                    public struct Box: Sendable {
                        public init() {}
                        public func one() -> Int { 0 + 1 }
                        public func two() -> Int { 1 + 1 }
                        public func three() -> Int { 2 + 1 }
                        package func inner() -> Int { 3 + 1 }
                    }

                    """,
                    "Sources/Kit Test Support/Support.swift": "public enum Support {}\n",
                    "Tests/Kit Tests/Box Tests.swift": """
                    import Kit
                    import Testing

                    @Suite struct `Box Tests` {
                        @Test func `one`() { #expect(Box().one() == 1, "a body of forty characters and more") }
                        @Test func `apart`() { #expect(1 + 1 == 2) }
                    }

                    """,
                    "Tests/Kit Tests/Other Tests.swift": """
                    import Kit
                    import Testing

                    @Suite struct `Other Tests` { @Test func `two`() { #expect(Box().two() == 2) } }

                    """,
                ]
                for (file, text) in files { try stage.write(text, to: "\(file)") }
                _ = try await stage.repository(".", origin: origin)
                let shared = ["swiftc", "-parse-as-library", "-index-store-path", "\(root)/b/out", "-I", "\(root)/b/debug"]
                try Fleet.Application.Compose.make("\(root)/b/debug")
                func module(_ name: Swift.String, _ file: Swift.String) -> [Swift.String] {
                    ["-package-name", "kit", "-module-name", name, "-emit-module", "-emit-module-path", "\(root)/b/debug/\(name).swiftmodule"]
                        + ["-emit-library", "-o", "\(root)/lib\(name).so", "\(root)/\(file)"]
                }
                let steps = [
                    module("Kit", "Sources/Kit/Box.swift"), module("Kit_Test_Support", "Sources/Kit Test Support/Support.swift"),
                    ["-module-name", "Kit_Tests", "-emit-library", "-o", "\(root)/Tests.so"] + ["Box", "Other"].map { "\(root)/Tests/Kit Tests/\($0) Tests.swift" },
                ]
                for step in steps {
                    let ran = try await Fleet.Application.Sweep.Lint.run(shared + step)
                    try #require(ran.code == 0, "\(ran.err)")
                }
                try stage.write("public enum Extra {}\n", to: "Other/Extra.swift")
                let release = ["swiftc", "-O", "-parse-as-library", "-index-store-path", "\(root)/b/release/index/store", "-I", "\(root)/b/debug", "-emit-library"]
                try stage.write("public enum Stranger {}\n", to: "Other/Stranger.swift")
                let stranger = try await Fleet.Application.Sweep.Lint.run(shared + ["-module-name", "Stranger", "-emit-library", "-o", "\(root)/s.so", "\(root)/Other/Stranger.swift"])
                try #require(stranger.code == 0, "\(stranger.err)")
                let spoil = "find \"$1\" -name 'Stranger.swift-*' | while read -r file; do echo no > \"$file\"; done"
                _ = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", spoil, "sh", "\(root)/b/out/v5/records"])
                try stage.write("no graph", to: "b/required/graphs/Old.symbols.json")
                let again = [
                    ["-package-name", "kit", "-module-name", "Kit", "-o", "\(root)/again.so", "\(root)/Sources/Kit/Box.swift", "\(root)/Other/Extra.swift"],
                    ["-module-name", "Kit_Tests", "-o", "\(root)/more.so", "\(root)/Tests/Kit Tests/Box Tests.swift"],
                ]
                for step in again {
                    let ran = try await Fleet.Application.Sweep.Lint.run(release + step)
                    try #require(ran.code == 0, "\(ran.err)")
                }
                return stage
            }

            @Test(.hang)
            func `rule codes test --required --built prints each declaration's state and each stray test, and builds nothing`() async throws {
                let stage = try await Self.built("https://github.com/rule-codes/kit")
                let ended = try await stage.run("test", "--required", "--built", "b")
                let lines = ended.out.split(separator: "\n").map(Swift.String.init)
                let place = "Tests/Kit Tests/Box Tests.swift"
                #expect(lines.contains { $0.hasPrefix("met\texample\tBox.one()\tSources/Kit/Box.swift:3\tby \"one\", \(place):5") })
                #expect(lines.contains { $0.hasPrefix("elsewhere\texample\tBox.two()\t") && $0.hasSuffix("Tests/Kit Tests/Other Tests.swift:4; it belongs in \"\(place)\"") })
                #expect(lines.contains { $0.hasPrefix("unmet\texample\tBox.three()\tSources/Kit/Box.swift:5\t") })
                #expect(lines.contains("stray\ttest\tapart\t\(place):6\trefers to nothing that \"Sources/Kit/Box.swift\" declares"))
                #expect(lines.contains { $0.hasPrefix("stray\ttest\ttwo\t") && $0.hasSuffix("\tno source file has this test file's name and folder") })
                #expect(lines.last?.hasSuffix(" unmet; 2 of 3 tests refer to nothing their source file declares") == true)
                #expect(!ended.out.contains("inner()"))
                #expect(ended.err.contains("rule codes test --required: symbol graph "))
            }

            @Test(.hang)
            func `with --json each line is an object, and in a product a package declaration counts too`() async throws {
                let stage = try await Self.built("git@github.com:rule-works/kit.git")
                let ended = try await stage.run("test", "--required", "--json", "--built", "\(stage.root)/b")
                let lines = try ended.out.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                func line(_ key: Swift.String, _ value: Swift.String) -> JSON { lines.first { Swift.String($0[key]) == value } ?? .null }
                let place = "Tests/Kit Tests/Box Tests.swift"
                let one = line("declaration", "Box.one()")
                #expect(Swift.String(one["state"]) == "met" && one["rule"] == .null)
                #expect(Swift.String(one["test"]) == "\(place):5 one")
                #expect(Swift.String(one["file"]) == "Sources/Kit/Box.swift" && Swift.Int(one["line"]) == 3)
                #expect(Swift.String(line("declaration", "Box.inner()")["state"]) == "unmet")
                #expect(line("declaration", "Box.inner()")["test"] == .null)
                let strays = lines.filter { Swift.String($0["state"]) == "stray" }
                #expect(strays.map { Swift.String($0["test"]) } == ["\(place):6 apart", "Tests/Kit Tests/Other Tests.swift:4 two"])
                #expect(Swift.String(strays.first?["source"] ?? .null) == "Sources/Kit/Box.swift" && strays.last?["source"] == .null)
                let bodies = lines.filter { Swift.String($0["state"]) == "body" }
                #expect(bodies.map { Swift.String($0["name"]) }.contains("one"))
                #expect(bodies.allSatisfy { Swift.String($0["body"]).count == 64 && !Swift.String($0["file"]).isEmpty && Swift.Int($0["line"]) != nil })
                let total = lines.last ?? .null
                #expect(Swift.Int(total["tests"]) == 3 && Swift.Int(total["strays"]) == 2)
                #expect(Swift.Int(total["declarations"]) == ["met", "elsewhere", "unmet"].reduce(0) { $0 + (Swift.Int(total[$1]) ?? 0) })
            }

            @Test(.hang)
            func `a module that the build directory does not hold is named`() async throws {
                let stage = try await Self.built("https://github.com/rule-codes/kit")
                Fleet.Application.Sweep.remove("\(stage.root)/b/debug")
                let ended = try await stage.run("test", "--required", "--built", "b")
                #expect(ended.err.contains("not counted: ") && ended.err.contains("no symbol graph of Kit from what \(stage.root)/b holds: "))
            }

            private static func refusal<Value>(_ body: () async throws(Fleet.Error) -> Value) async -> Swift.String {
                do throws(Fleet.Error) {
                    _ = try await body()
                    return ""
                } catch {
                    return "\(error)"
                }
            }

            @Test
            func `what cannot be read is named: a description, an index file and a file that is not there`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(await Self.refusal { () async throws(Fleet.Error) in try Required.modules(described: "no") }.contains("cannot read what swift package describe printed: "))
                #expect(try Required.modules(described: "{}").isEmpty)
                #expect(await Self.refusal { () async throws(Fleet.Error) in try Required.bytes("\(stage.root)/gone") }.contains("cannot read \(stage.root)/gone: "))
                try stage.write("ab\u{E9}", to: "text")
                #expect(try Required.bytes("\(stage.root)/text") == [0x61, 0x62, 0xC3, 0xA9])
                let path = "\(stage.root)/\(Compiler.Symbol.Index.path(record: "a.swift-1"))"
                try Fleet.Application.Compose.make(Swift.String(path[..<(path.lastIndex(of: "/") ?? path.endIndex)]))
                try Fleet.Application.Compose.write("no index", at: path)
                #expect(await Self.refusal { () async throws(Fleet.Error) in try Required.occurrences("a.swift-1", in: stage.root) }.contains("cannot read the index file \(path): "))
            }

            @Test
            func `a build without an index is not compared, and sources below a build folder are left out`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.package, to: "Package.swift")
                try stage.write("let a = 1\n", to: "Sources/Kit/A.swift")
                try stage.write("let b = 1\n", to: "Sources/Kit/.build/B.swift")
                let required = Required(root: stage.root, json: false)
                #expect(try required.texts(under: "Sources") == ["Sources/Kit/A.swift": "let a = 1\n"])
                let said = await Self.refusal { () async throws(Fleet.Error) in try await required.compared([], isProduct: false) }
                #expect(said.contains("the build wrote no index: none of \(stage.root)/.build/out/v5, "))
            }

            @Test
            func `a source is read from the debug build's index and a test from the release build's, in whichever order they come`() async {
                func said(_ file: Swift.String, isTest: Swift.Bool, _ order: [Swift.Bool]) async -> Swift.String {
                    let units = order.map { isDebug in
                        let path = Path(checking: "/r/\(file)")
                        return (
                            store: isDebug ? "/none/debug" : "/none/release", unit: Compiler.Symbol.Index.Unit(module: "M", file: path, isDebug: isDebug, records: [.init(file: path, record: "a-1")])
                        )
                    }
                    return await Self.refusal { () async throws(Fleet.Error) in
                        try Required(root: "/r", json: false).own(units, files: [file], tests: isTest ? [file] : [])
                    }
                }
                for order in [[true, false], [false, true], [false, true, false], [true, false, true]] {
                    let (source, test) = (await said("Sources/A.swift", isTest: false, order), await said("Tests/A.swift", isTest: true, order))
                    #expect(source.contains("/none/debug/"))
                    #expect(test.contains("/none/release/"))
                }
                let only = await said("Sources/A.swift", isTest: false, [false])
                #expect(only.contains("/none/release/"))
            }

            @Test
            func `a package is a product's when its origin is one of rule-works, and none without an origin`() async throws {
                let stage = try Fleet.Application.Stage()
                for (folder, origin, isProduct) in [
                    ("a", "https://github.com/rule-works/a", true), ("b", "git@github.com:rule-works/b.git", true), ("c", "https://github.com/rule-codes/c", false), ("d", "", false),
                ] {
                    _ = try await stage.repository("\(folder)", origin: origin)
                    #expect(try await Required(root: "\(stage.root)/\(folder)", json: false).isProduct() == isProduct, "\(folder)")
                }
            }

            @Test(.hang)
            func `a package whose tests are a package of their own is read from their build folder`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "exit 1")
                for tests in ["", ", targets: [.testTarget(name: \"Kit Tests\")]"] {
                    try stage.write("let package = Package(name: \"kit\"\(tests))\n", to: "kit/Package.swift")
                    try stage.write("let package = Package(name: \"tests\")\n", to: "kit/Tests/Package.swift")
                    _ = try await stage.run("test", "--required", "--built", "b", in: "kit")
                }
                let kit = "\(stage.root)/kit"
                #expect(
                    try stage.calls == ["\(kit)/b/tests", "\(kit)/b"].map { "swift package --package-path \(kit) --scratch-path \($0) describe --type json" }
                )
            }

            @Test(.hang)
            func `a current directory that is gone cannot be resolved`() async throws {
                let scene = try Scene()
                try scene.write("", at: "gone/x")
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("gone")
                        scene.remove()
                        do throws(Fleet.Error) {
                            _ = try Fleet.Application.Test.Required.here(json: false)
                            Issue.record("a folder that is gone was resolved")
                        } catch {
                            #expect("\(error)".contains("cannot resolve the current directory: "))
                        }
                    }
                }
            }

            @Test(.hang)
            func `names are demangled 200 at a time, and a failure is said`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "shift 2; for name; do echo \"$name!\"; done; exit \"${CODE:-0}\"")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        let identifiers = Swift.Set((0..<401).map { "s:\($0)" })
                        let names = try await Fleet.Application.Test.Required.demangled(identifiers)
                        #expect(names.count == 401)
                        #expect(names["s:400"] == "$s400!" && names["s:0"] == "$s0!")
                        #expect(try await Fleet.Application.Test.Required.demangled([]).isEmpty)
                    }
                }
                #expect(try stage.calls.count == 3)
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, ["CODE": "1"])
                        do throws(Fleet.Error) {
                            _ = try await Fleet.Application.Test.Required.demangled(["s:1"])
                            Issue.record("a failed demangle gave names")
                        } catch {
                            #expect("\(error)".contains("swift demangle failed: "))
                        }
                    }
                }
            }
        }
    #endif
#endif
