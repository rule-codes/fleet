#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Git
    import Fleet
    import Compiler_Symbol_Index
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Package Tests` {
        static let file = "Sources/Kit/A.swift"
        static let test = "Tests/Kit Tests/A Tests.swift"

        static func symbol(
            _ identifier: Swift.String,
            _ kind: Swift.String,
            _ name: Swift.String,
            line: Text.Line.Number,
            access: Swift.String = "public",
            declaration: Swift.String = "",
            requirements: [Swift.String] = [],
            file: Swift.String = file,
            signature: Swift.String = "",
            availability: Swift.String = "",
            spi: Swift.Bool = false
        ) -> Compiler.Symbol {
            .init(
                identifier: identifier,
                kind: kind,
                components: name.split(separator: ".").map(Swift.String.init),
                access: access,
                declaration: declaration,
                requirements: requirements,
                location: "file:///kit/\(file)",
                line: line,
                signature: signature,
                availability: availability,
                spi: spi
            )
        }

        static func use(
            _ identifier: Swift.String,
            _ name: Swift.String = "",
            line: Text.Line.Number,
            roles: Compiler.Symbol.Index.Role = .reference,
            relations: [Compiler.Symbol.Index.Relation] = []
        ) -> Compiler.Symbol.Index.Occurrence {
            .init(symbol: .init(kind: .function, name: name, identifier: identifier), roles: roles, line: line, relations: relations)
        }

        static func report(
            _ sources: [Swift.String: Swift.String],
            _ symbols: [Compiler.Symbol],
            _ relationships: [Compiler.Symbol.Relationship] = [],
            tests: [Swift.String: Swift.String] = [:],
            records: [Swift.String: [Compiler.Symbol.Index.Occurrence]] = [:],
            laws: Fleet.Required.Laws = .init(),
            isProduct: Swift.Bool = false
        ) -> Fleet.Required.Report {
            .init(
                .init(
                    root: "/kit",
                    targets: [.init(name: "Kit", directory: "Sources/Kit")],
                    graphs: [.init(module: "Kit", symbols: symbols, relationships: relationships)],
                    sources: sources,
                    tests: tests,
                    records: records,
                    isProduct: isProduct
                ),
                laws: laws
            )
        }

        static func said(_ report: Fleet.Required.Report) -> [Swift.String] {
            report.obligations.map { "\($0.declaration) | \($0.kind.spelled) | \($0.detail)" }
        }

        static func states(_ report: Fleet.Required.Report) -> [Swift.String] {
            report.obligations.map { obligation in
                switch obligation.state {
                case .met(let test): "met by \(test.name)"
                case .elsewhere(let test): "elsewhere by \(test.name)"
                case .unmet: "unmet"
                }
            }
        }

        static func of(_ member: Swift.String, _ type: Swift.String) -> Compiler.Symbol.Relationship {
            .init(kind: "memberOf", source: member, target: type)
        }

        static func conforms(_ type: Swift.String, _ identifier: Swift.String, _ name: Swift.String, when requirements: Swift.String = "") -> Compiler.Symbol.Relationship {
            .init(kind: "conformsTo", source: type, target: identifier, fallback: name, requirements: requirements)
        }
    }

    extension `Fleet.Required.Package Tests` {
        @Test(arguments: [
            ("public", "", false, "A.f()", false, true),
            ("open", "", false, "A.f()", false, true),
            ("package", "", false, "A.f()", false, false),
            ("package", "", false, "A.f()", true, true),
            ("internal", "", false, "A.f()", true, false),
            ("public", "* unavailable", false, "A.f()", false, false),
            ("public", "", true, "A.f()", false, false),
            ("public", "", false, "A._f()", false, false),
            ("public", "", false, "A._1()", false, true),
        ])
        func `a declaration owes a test when a user of the package can call it`(
            access: Swift.String,
            availability: Swift.String,
            spi: Swift.Bool,
            name: Swift.String,
            isProduct: Swift.Bool,
            owes: Swift.Bool
        ) {
            let last = name.dropFirst(2)
            let report = Self.report(
                [Self.file: "extension A {\n    func \(last == "_1()" ? "`_1`()" : last) { compute(1) }\n}"],
                [Self.symbol("s:3Kit1AV1f", "method", name, line: 2, access: access, availability: availability, spi: spi)],
                isProduct: isProduct
            )
            #expect(report.obligations.isEmpty != owes)
        }

        @Test func `a symbol of another file, of no file, or listed twice is not owed again`() {
            let one = Self.symbol("s:3Kit1f", "func", "f()", line: 1)
            let outside = Compiler.Symbol(identifier: "s:3Kit1g", kind: "func", components: ["g()"], declaration: "", location: "file:///other/Sources/Kit/A.swift", line: 1)
            let unknown = Self.symbol("s:3Kit1h", "func", "h()", line: 1, file: "Sources/Kit/B.swift")
            #expect(Self.said(Self.report([Self.file: "func f() { compute(1) }"], [one, outside, unknown, one])) == ["f() | example | "])
        }

        @Test func `a line no file can have leaves its declaration out`() {
            let far = Self.symbol("s:3Kit1f", "func", "f()", line: .init(.max))
            #expect(Self.said(Self.report([Self.file: "func f() { compute(1) }"], [far])) == [])
        }

        @Test func `a deinitializer with a body owes an example of its effect, an empty one nothing`() {
            let symbols = [Self.symbol("s:3Kit1AC", "class", "A", line: 1), Self.symbol("s:3Kit1ACfd", "deinit", "A.deinit", line: 2)]
            let member = [Self.of("s:3Kit1ACfd", "s:3Kit1AC")]
            #expect(Self.said(Self.report([Self.file: "class A {\n    deinit { close() }\n}"], symbols, member)) == ["A.deinit | example | , by the effect it has"])
            #expect(Self.said(Self.report([Self.file: "class A {\n    deinit {}\n}"], symbols, member)) == [])
        }

        @Test func `a macro owes an example, and a function that never returns nothing`() {
            let symbols = [
                Self.symbol("s:3Kit4made", "macro", "made()", line: 1),
                Self.symbol("s:3Kit4stop", "func", "stop()", line: 2, signature: "func stop() -> <s:s5NeverO>"),
            ]
            #expect(Self.said(Self.report([Self.file: "\nfunc stop() -> Never { exit(1) }"], symbols)) == ["made() | example | "])
        }

        @Test func `a case of an error owes a refusal, a case of another type nothing`() {
            let symbols = [Self.symbol("s:3Kit1EO", "enum", "E", line: 1), Self.symbol("s:3Kit1EO4late", "enum.case", "E.late", line: 1)]
            let member = Self.of("s:3Kit1EO4late", "s:3Kit1EO")
            let source = [Self.file: "enum E { case late }"]
            #expect(
                Self.said(Self.report(source, symbols, [member, Self.conforms("s:3Kit1EO", "s:s5ErrorP", "Swift.Error")]))
                    == ["E.late | refusal | make a call fail with E.late and expect that case"]
            )
            #expect(Self.said(Self.report(source, symbols, [member])) == [])
            let conditional = Self.conforms("s:3Kit1EO", "s:s5ErrorP", "Swift.Error", when: "A: Error")
            #expect(Self.said(Self.report(source, symbols, [member, conditional])) == [])
        }

        @Test func `an enum with raw values or an order owes the list of its cases`() {
            let symbols = [Self.symbol("s:3Kit1EO", "enum", "E", line: 1), Self.symbol("s:3Kit1EO1a", "enum.case", "E.a", line: 1)]
            let member = Self.of("s:3Kit1EO1a", "s:3Kit1EO")
            let source = [Self.file: "enum E: String { case a }"]
            #expect(Self.said(Self.report(source, symbols, [member, Self.conforms("s:3Kit1EO", "s:SY", "Swift.RawRepresentable")])) == ["E | snapshot | all its cases and raw values"])
            #expect(Self.said(Self.report(source, symbols, [member, Self.conforms("s:3Kit1EO", "s:SL", "Swift.Comparable")])) == ["E | snapshot | all its cases, in order,"])
            #expect(Self.said(Self.report(source, symbols, [member])) == [])
            #expect(Self.said(Self.report(source, [symbols[0]], [Self.conforms("s:3Kit1EO", "s:SY", "Swift.RawRepresentable")])) == [])
        }

        @Test func `an enum that writes its raw value or its order owes the round trip or the law, not the list`() {
            func said(_ member: Swift.String, _ name: Swift.String, _ identifier: Swift.String, _ conformance: Swift.String) -> [Swift.String] {
                Self.said(
                    Self.report(
                        [Self.file: "enum E {\n    case a\n    \(member)\n}"],
                        [
                            Self.symbol("s:3Kit1EO", "enum", "E", line: 1), Self.symbol("s:3Kit1EO1a", "enum.case", "E.a", line: 2),
                            Self.symbol("s:3Kit1EO1w", "method", "E.\(name)", line: 3),
                        ],
                        [Self.of("s:3Kit1EO1a", "s:3Kit1EO"), Self.of("s:3Kit1EO1w", "s:3Kit1EO"), Self.conforms("s:3Kit1EO", identifier, conformance)],
                        laws: .init(requirements: [identifier: [name]])
                    )
                )
            }
            #expect(said("var rawValue: Int { code + 1 }", "rawValue", "s:SY", "Swift.RawRepresentable") == ["E: Swift.RawRepresentable | round trip |  of Swift.RawRepresentable for E"])
            #expect(said("func less(_ a: E) -> Bool { code < a.code + 1 }", "less(_:)", "s:SL", "Swift.Comparable") == ["E: Swift.Comparable | law |  of Swift.Comparable for E"])
        }

        static func cases(_ property: Swift.String, of kind: Swift.String) -> [Swift.String] {
            said(
                report(
                    [file: "\(kind) A {\n    \(property)\n}"],
                    [symbol("s:3Kit1AV", kind, "A", line: 1), symbol("s:3Kit1AV8allCases", "type.property", "A.allCases", line: 2)],
                    [of("s:3Kit1AV8allCases", "s:3Kit1AV"), conforms("s:3Kit1AV", "s:s12CaseIterableP", "Swift.CaseIterable")],
                    laws: .init(requirements: ["s:s12CaseIterableP": ["allCases"]])
                )
            )
        }

        @Test(arguments: [
            ("struct", "static let allCases: [A] = [.yes, .no]"), ("class", "static let allCases = [A.yes, A(\"no\")]"),
        ])
        func `a list of all cases that is written by hand on an open type owes no law`(kind: Swift.String, property: Swift.String) {
            #expect(Self.cases(property, of: kind) == [])
        }

        @Test(arguments: [
            ("enum", "static let allCases: [A] = [.yes, .no]"), ("struct", "static let allCases: [A] = [.yes, A.yes]"),
            ("struct", "static let allCases: [A] = make()"), ("struct", "static let allCases: [A] = some + [.no]"),
            ("struct", "static var allCases: [A] { [.yes, .no] }"),
        ])
        func `a list of all cases that can be wrong still owes its law`(kind: Swift.String, property: Swift.String) {
            #expect(Self.cases(property, of: kind) == ["A: Swift.CaseIterable | law |  of Swift.CaseIterable for A"])
        }

        static func trips(
            _ target: Swift.String,
            _ initializer: Swift.String,
            stored: Swift.String = "let rawValue: String",
            named: Swift.String = "init(value:)"
        ) -> [Swift.String] {
            said(
                report(
                    [file: "struct A {\n    \(stored)\n    \(target)\n    \(initializer)\n}"],
                    [
                        symbol("s:3Kit1AV", "struct", "A", line: 1), symbol("s:3Kit1AV8rawValue", "property", "A.rawValue", line: 2),
                        symbol("s:3Kit1AVto", "init", "A.\(named)", line: 3), symbol("s:3Kit1AVraw", "init", "A.init(rawValue:)", line: 4),
                    ],
                    [
                        of("s:3Kit1AV8rawValue", "s:3Kit1AV"), of("s:3Kit1AVto", "s:3Kit1AV"), of("s:3Kit1AVraw", "s:3Kit1AV"),
                        conforms("s:3Kit1AV", "s:SY", "Swift.RawRepresentable"),
                    ],
                    laws: .init(requirements: ["s:SY": ["rawValue", "init(rawValue:)"]])
                )
            )
            .filter { $0.contains("round trip") }
        }

        @Test(arguments: [
            ("init(value: String) { self.rawValue = value }", "init?(rawValue: String) { self.init(value: rawValue) }", "init(value:)"),
            ("init(_ text: String) { self.rawValue = text }", "init(rawValue: String) { self.init(rawValue) }", "init(_:)"),
        ])
        func `an initializer that stores the raw value unchanged owes no round trip`(
            target: Swift.String,
            initializer: Swift.String,
            named: Swift.String
        ) {
            #expect(Self.trips(target, initializer, named: named) == [])
        }

        @Test(arguments: [
            ("init(value: String) { self.rawValue = value.lowercased() }", "init?(rawValue: String) { self.init(value: rawValue) }"),
            ("init(value: String) { self.rawValue = value }", "init?(rawValue: String) { self.init(value: rawValue.lowercased()) }"),
            ("init(value: String) { self.rawValue = value }", "init?(rawValue: String) { guard ok else { return nil }; self.init(value: rawValue) }"),
            ("init?(value: String) { self.rawValue = value }", "init?(rawValue: String) { self.init(value: rawValue) }"),
            ("init(value: Substring) { self.rawValue = value }", "init?(rawValue: String) { self.init(value: rawValue) }"),
        ])
        func `an initializer that can refuse or change the raw value still owes its round trip`(target: Swift.String, initializer: Swift.String) {
            #expect(Self.trips(target, initializer) == ["A: Swift.RawRepresentable | round trip |  of Swift.RawRepresentable for A"])
        }

        @Test func `an initializer that hands over to another, and is not the one from the raw value, still owes its example`() {
            let report = Self.report(
                [Self.file: "struct A {\n    let rawValue: String\n    init(other: String) { self.rawValue = other }\n    init(value: String) { self.init(\n        other: value) }\n}"],
                [
                    Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AVother", "init", "A.init(other:)", line: 3),
                    Self.symbol("s:3Kit1AVvalue", "init", "A.init(value:)", line: 4),
                ],
                [Self.of("s:3Kit1AVother", "s:3Kit1AV"), Self.of("s:3Kit1AVvalue", "s:3Kit1AV")]
            )
            #expect(report.obligations.map(\.declaration) == ["A.init(value:)"])
        }

        @Test func `a raw value that is computed still owes its round trip`() {
            let initializer = "init?(rawValue: String) { self.init(value: rawValue) }"
            let owed = Self.trips("init(value: String) { self.text = value }", initializer, stored: "var rawValue: String { text.lowercased() }")
            #expect(owed == ["A: Swift.RawRepresentable | round trip |  of Swift.RawRepresentable for A"])
        }

        @Test func `the constants of a type in one file owe one list, those outside a type one without a name before it`() {
            let symbols = [
                Self.symbol("s:3Kit1AV3one", "type.property", "A.one", line: 2),
                Self.symbol("s:3Kit1AV3two", "type.property", "A.two", line: 3),
                Self.symbol("s:3Kit5three", "var", "three", line: 5),
            ]
            let source = [Self.file: "extension A {\n    static let one = 1\n    static let two = 2\n}\nlet three = 3"]
            let members = [Self.of("s:3Kit1AV3one", "s:3Kit1AV"), Self.of("s:3Kit1AV3two", "s:3Kit1AV")]
            #expect(Self.said(Self.report(source, symbols, members)) == ["A: one, two | snapshot | all these constants", "three | snapshot | all these constants"])
            #expect(
                Self.said(Self.report(source, symbols, members, records: [Self.file: [Self.use("s:3Kit5three", line: 5, roles: .definition, relations: [Self.overrides("s:5Other1PP5three")])]]))
                    == ["A: one, two | snapshot | all these constants"]
            )
        }

        static func rawChecked(_ other: Swift.String) -> [Swift.String] {
            said(
                report(
                    [
                        file: """
                        struct A {
                            let rawValue: String
                            init?(rawValue: String) { guard f(rawValue) else { return nil }; self.rawValue = rawValue }
                            \(other)
                        }
                        """
                    ],
                    [
                        symbol("s:3Kit1AV", "struct", "A", line: 1), symbol("s:3Kit1AV8rawValue", "property", "A.rawValue", line: 2),
                        symbol("s:3Kit1AVraw", "init", "A.init(rawValue:)", line: 3),
                    ],
                    [
                        of("s:3Kit1AV8rawValue", "s:3Kit1AV"), of("s:3Kit1AVraw", "s:3Kit1AV"),
                        conforms("s:3Kit1AV", "s:SY", "Swift.RawRepresentable"),
                    ],
                    laws: .init(requirements: ["s:SY": ["rawValue", "init(rawValue:)"]])
                )
            )
        }

        @Test func `a checked raw value that is stored unchanged owes its refusal and no round trip`() {
            #expect(Self.rawChecked("") == ["A.init(rawValue:) | example | ", "A.init(rawValue:) | refusal | give it an input it refuses and expect nil"])
        }

        @Test func `a checked raw value that another initializer can pass by still owes its round trip`() {
            #expect(Self.rawChecked("init(_ text: String) { self.rawValue = text }").contains { $0.contains("round trip") })
        }

        static func routed(_ body: Swift.String) -> [Swift.String] {
            said(
                report(
                    [file: "extension A {\n    static var route: HTTP.Route<Input> { \(body) }\n}"],
                    [symbol("s:3Kit1AV5route", "type.property", "A.route", line: 2)],
                    [of("s:3Kit1AV5route", "s:3Kit1AV"), conforms("s:3Kit1AV", "s:4Http6RoutedP", "HTTP.Routed")],
                    laws: .init(suites: ["law": ["s:4Http6RoutedP"]], requirements: ["s:4Http6RoutedP": ["route"]])
                )
            )
        }

        @Test func `a route that the builder reads and prints from one description owes no law`() {
            #expect(Self.routed(".get; \"a\"") == [])
        }

        @Test func `a route with a reader of its own owes its law`() {
            #expect(Self.routed(".get; Reader()") == ["A: HTTP.Routed | law |  of HTTP.Routed for A"])
        }

        static func constant(_ name: Swift.String, _ value: Swift.String, isProduct: Swift.Bool = false) -> [Swift.String] {
            let symbols = [Self.symbol("s:3Kit1AV1a", "type.property", "A.\(name)", line: 2)]
            let source = [Self.file: "extension A {\n    static let \(name) = \(value)\n}"]
            return Self.said(Self.report(source, symbols, [Self.of("s:3Kit1AV1a", "s:3Kit1AV")], isProduct: isProduct))
        }

        @Test(arguments: [
            ("scroll", "Self(\"scroll\")"), ("slide", "\"slide\""), ("`extension`", ".init(\"extension\")"),
            ("none", "A.Length(0)"), ("zero", "Self(raw: 0)"), ("empty", "Self(unchecked: \"\")"), ("empty", "[]"),
            ("strict", "Self(spaces: true, bits: true)"), ("lenient", ".init(spaces: false, bits: false)"),
        ])
        func `a constant that only restates its name owes no snapshot`(name: Swift.String, value: Swift.String) {
            #expect(Self.constant(name, value) == [])
        }

        @Test(arguments: [
            ("untilFound", "Self(\"until-found\")"), ("json", "\"application/json\""), ("alphabet", "A.Alphabet(\"ABC\")"),
            ("table", "[\"table\"]"), ("none", "Self(1)"), ("first", "Self(0)"), ("title", "\"\""),
            ("strict", "Self(true, true)"), ("strict", "Self(spaces: true, limit: 76)"), ("scroll", "Self(\"scroll\", other: \"b\")"),
        ])
        func `a constant whose value a reader can get wrong still owes its snapshot`(name: Swift.String, value: Swift.String) {
            let owed = Self.constant(name, value)
            #expect(owed == ["A: \(name.filter { $0 != "`" }) | snapshot | all these constants"])
        }

        @Test(arguments: ["50", "-1", "Self(1.5)", "true", "PageSize(rows: 50)"])
        func `a number or a truth is chosen in a product, and copied from a source outside one`(value: Swift.String) {
            #expect(Self.constant("shown", value, isProduct: true) == [])
            #expect(Self.constant("shown", value) == ["A: shown | snapshot | all these constants"])
        }

        @Test(arguments: ["date", "date = .date()", "date: A = A.date()", "textPlain = A.MediaType.textPlain"])
        func `a constant that only repeats the name of a member or a call owes nothing`(declared: Swift.String) {
            let parts = declared.split(separator: "=", maxSplits: 1).map(Swift.String.init)
            let name = parts[0].split(separator: ":")[0].filter { $0 != " " }
            let value = parts.count == 2 ? parts[1] : ".date()"
            #expect(Self.constant(name, value) == [])
        }

        @Test(arguments: [
            ("text", ".search()", "A.text | example | "), ("date", ".date(1, 2)", "A.date | example | "),
            ("date", "make.date()", "A.date | example | "), ("english", ".en", "A: english | snapshot | all these constants"),
        ])
        func `a constant that names another member or passes an argument still owes its test in a library`(
            name: Swift.String,
            value: Swift.String,
            owed: Swift.String
        ) {
            #expect(Self.constant(name, value) == [owed])
        }

        @Test(arguments: [".en", "A.Language.en", "Self(.en)", ".search()"])
        func `a member that a constant of a product names is its choice`(value: Swift.String) {
            #expect(Self.constant("english", value, isProduct: true) == [])
        }

        @Test(arguments: ["[.en, .nl]", ".categories([.phrasing])", "\"until-found\""])
        func `a hand picked set or a text that differs from the name stays asked in a product`(value: Swift.String) {
            #expect(Self.constant("english", value, isProduct: true).count == 1)
        }

        static func naming(_ declared: Swift.String, sibling: Swift.String = "static let en = A(\"en\")") -> [Swift.String] {
            let symbols = [
                Self.symbol("s:3Kit1AV2en", "type.property", "A.en", line: 2),
                Self.symbol("s:3Kit1AV7english", "type.property", "A.english", line: 3),
            ]
            let source = [Self.file: "extension A {\n    \(sibling)\n    \(declared)\n}"]
            let members = [Self.of("s:3Kit1AV2en", "s:3Kit1AV"), Self.of("s:3Kit1AV7english", "s:3Kit1AV")]
            return Self.said(Self.report(source, symbols, members)).filter { $0.contains("english") }
        }

        @Test(arguments: [
            "static let english = en", "static let english = A.en", "static let english = Self.en", "static let english: A = .en",
            "static let english = [en]", "static let english = [Self.en]", "static let english: [A] = [.en]",
            "static let english: Set<Self> = [.en]", "static var english: A { en }", "static var english: [A] { [en] }",
        ])
        func `a constant that only names another constant of its type, alone or in a list, owes nothing`(declared: Swift.String) {
            #expect(Self.naming(declared) == [])
        }

        @Test(arguments: [
            "static let english = nl", "static let english = [en, en]", "static let english: B = .en", "static let english: [B] = [.en]",
            "static let english: Model = [en]", "static let english = B.en", "static let english = en.lowercased()",
            "static let english = [B.en]",
        ])
        func `a constant that names something else, a set or a value made from a constant still owes its test`(declared: Swift.String) {
            #expect(Self.naming(declared).count == 1)
        }

        @Test func `a constant that names a value that can change still owes its test`() {
            #expect(Self.naming("static let english = en", sibling: "static var en = A(\"en\")").count == 1)
        }

        static func listed(_ declared: Swift.String, named name: Swift.String = "allCases") -> [Swift.String] {
            said(
                report(
                    [file: "extension A {\n    \(declared)\n}"],
                    [symbol("s:3Kit1AP1v", "type.property", "A.\(name)", line: 2)],
                    [of("s:3Kit1AP1v", "s:3Kit1AP")]
                )
            )
        }

        @Test(arguments: [
            "static var allCases: [Self] { [true, false] }", "static var allCases: [Self] { [false, true] }",
            "static let allCases = [true, false]",
        ])
        func `a list of all cases that holds both truths owes nothing`(declared: Swift.String) {
            #expect(Self.listed(declared) == [])
        }

        @Test(arguments: [
            ("allCases", "static var allCases: [Self] { [true] }"), ("allCases", "static var allCases: [Self] { [true, true] }"),
            ("allCases", "static var allCases: [Self] { [\"on\", \"off\"] }"), ("defaults", "static var defaults: [Self] { [true, false] }"),
        ])
        func `another list of truths or texts still owes its test`(name: Swift.String, declared: Swift.String) {
            #expect(Self.listed(declared, named: name).count == 1)
        }

        static func initialized(_ statement: Swift.String, parameters: Swift.String = "", isProduct: Swift.Bool = false) -> [Swift.String] {
            let symbols = [Self.symbol("s:3Kit1AVi", "init", "A.init(\(parameters.isEmpty ? "" : "_:"))", line: 2)]
            let source = [Self.file: "struct A {\n    init(\(parameters)) { \(statement) }\n}"]
            return Self.said(Self.report(source, symbols, [Self.of("s:3Kit1AVi", "s:3Kit1AV")], isProduct: isProduct))
        }

        @Test(arguments: [
            "self.value = .boolean(true)", "self = .boolean(false)", "self.init(true)", "self.value = Value.flags(a: true, b: false)",
            "self.entries = []", "self.entries = [:]", "self.value = nil", "self.text = \"\"",
        ])
        func `an initializer without input that only restates a truth or nothing owes no example`(statement: Swift.String) {
            #expect(Self.initialized(statement) == [])
        }

        @Test(arguments: [
            "self.limit = 76", "self.on = true", "self.value = .length(76)", "self.value = .text(\"until-found\")",
            "self.value = .categories([.phrasing])", "self.table = [1, 2]", "self.value = make(true)",
            "self.value = .boolean(true); self.on = true",
        ])
        func `an initializer without input whose value a reader can get wrong still owes its example`(statement: Swift.String) {
            #expect(Self.initialized(statement) == ["A.init() | example | "])
        }

        @Test(arguments: ["self.limit = 76", "self.on = true", "self.value = .length(76)", "self.language = .en", "self.init(.en)"])
        func `a number, truth or member that an initializer of a product stores is its choice`(statement: Swift.String) {
            #expect(Self.initialized(statement, isProduct: true) == [])
        }

        @Test func `an initializer with input that stores a truth still owes its example`() {
            #expect(Self.initialized("self.value = .boolean(true)", parameters: "_ a: Int") == ["A.init(_:) | example | "])
        }

        static func overrides(_ requirement: Swift.String) -> Compiler.Symbol.Index.Relation {
            .init(roles: .override, symbol: .init(kind: .other, name: "", identifier: requirement))
        }

        @Test func `a setter is set and read back, a failable initializer refuses an input`() {
            let symbols = [
                Self.symbol("s:3Kit1AV1a", "property", "A.a", line: 2),
                Self.symbol("s:3Kit1AVi", "init", "A.init(_:)", line: 3),
                Self.symbol("s:3Kit1AVs", "subscript", "A.subscript(_:)", line: 4),
            ]
            let source =
                "struct A {\n    var a: Int { get { b } set { b = newValue } }\n    init?(_ b: Int) { guard b > 0 else { return nil }; self.b = b }\n    subscript(_ i: Int) -> Int { i + b }\n}"
            #expect(
                Self.said(Self.report([Self.file: source], symbols)) == [
                    "A.a | example | , and set it and read it back",
                    "A.init(_:) | example | ",
                    "A.init(_:) | refusal | give it an input it refuses and expect nil",
                    "A.subscript(_:) | example | ",
                ]
            )
        }

        @Test(arguments: [
            ("static var a: String { \"time\" }", false), ("static var a: Self { \"yes\" }", false), ("static let a: Self = .extension(\"pptx\")", false),
            ("static var a: Set<C> { [.flow, .phrasing] }", true), ("static let a: C = .init(model: .categories([.phrasing]))", true),
            ("static var a: String { b + \"c\" }", true),
        ])
        func `a declaration that is only a literal owes no example, a table does`(member: Swift.String, owes: Swift.Bool) {
            let symbols = [Self.symbol("s:3Kit1AV1a", "type.property", "A.a", line: 2)]
            let relationships = [Self.of("s:3Kit1AV1a", "s:3Kit1AV"), Self.conforms("s:3Kit1AV", "s:5Other1PP", "Other.P")]
            let records = [Self.file: [Self.use("s:3Kit1AV1a", line: 2, roles: .definition, relations: [Self.overrides("s:5Other1PP1a")])]]
            let report = Self.report([Self.file: "extension A {\n    \(member)\n}"], symbols, relationships, records: records)
            #expect(Self.said(report) == (owes ? ["A.a | example | "] : []))
        }

        @Test(arguments: [("rawValue", false), ("rawValue.lowercased()", true)])
        func `a property that only hands over owes no example, one that changes it does`(value: Swift.String, owes: Swift.Bool) {
            let symbols = [Self.symbol("s:3Kit1AV1a", "property", "A.a", line: 2)]
            let report = Self.report([Self.file: "extension A {\n    var a: String { \(value) }\n}"], symbols)
            #expect(Self.said(report) == (owes ? ["A.a | example | "] : []))
        }

        @Test func `two declarations of one name are told apart by their requirements`() {
            let symbols = [
                Self.symbol("s:3Kit1AV1f1", "method", "A.f()", line: 1, requirements: ["B: Hashable", "C: Equatable"]),
                Self.symbol("s:3Kit1AV1f2", "method", "A.f()", line: 2),
                Self.symbol("s:3Kit1AV1g", "method", "A.g()", line: 3, requirements: ["B: Hashable"]),
            ]
            let source = "func f() { compute(1) }\nfunc f() { compute(2) }\nfunc g() { compute(3) }"
            #expect(
                Self.said(Self.report([Self.file: source], symbols)) == [
                    "A.f() where B: Hashable, C: Equatable | example | ", "A.f() | example | ", "A.g() | example | ",
                ]
            )
        }

        @Test func `a statement and a drawing owe one snapshot a name and file, and none in a product`() {
            let symbols = [
                Self.symbol("s:3Kit1AV4find", "method", "A.find()", line: 1, declaration: "func find() -> SQL.Select<A>"),
                Self.symbol("s:3Kit1AV4card", "method", "A.card()", line: 2, signature: "func card() -> <s:3Kit4CardV>"),
                Self.symbol("s:3Kit1AV4page", "method", "A.page()", line: 3, signature: "func page() -> <s:5Other4PageP>"),
            ]
            let source = [Self.file: "func find() -> SQL.Select<A> { all.filter(1) }\nfunc card() -> Card { all.card(1) }\nfunc page() -> some Page { all.page(1) }"]
            let relationships = [Self.conforms("s:3Kit4CardV", "s:5Other4ViewP", "Other.View"), Self.conforms("s:3Kit5SheetV", "s:5Other4PageP", "Other.Document")]
            #expect(
                Self.said(Self.report(source, symbols, relationships)) == ["A.find() | snapshot | A.find()", "A.card() | snapshot | A.card()", "A.page() | snapshot | A.page()"]
            )
            #expect(Self.said(Self.report(source, symbols, relationships, isProduct: true)) == [])
            #expect(Self.said(Self.report(source, symbols)) == ["A.find() | snapshot | A.find()", "A.card() | example | ", "A.page() | example | "])
        }

        @Test func `a type that is drawn owes one snapshot however many such conformances it has, and none in a product`() {
            let symbols = [
                Self.symbol("s:3Kit1AV", "struct", "A", line: 1),
                Self.symbol("s:3Kit1AV4body", "property", "A.body", line: 2),
                Self.symbol("s:3Kit1AV5style", "property", "A.style", line: 3),
            ]
            let relationships = [
                Self.of("s:3Kit1AV4body", "s:3Kit1AV"), Self.of("s:3Kit1AV5style", "s:3Kit1AV"),
                Self.conforms("s:3Kit1AV", "s:5Other4ViewP", "Other.View"), Self.conforms("s:3Kit1AV", "s:5Other5SheetP", "Other.Document"),
            ]
            let source = [Self.file: "struct A {\n    var body: Int { compute(1) }\n    var style: Int { compute(2) }\n}"]
            let laws = Fleet.Required.Laws(requirements: ["s:5Other4ViewP": ["body"], "s:5Other5SheetP": ["style"]])
            #expect(Self.said(Self.report(source, symbols, relationships, laws: laws)) == ["A: Other.Document | snapshot | A"])
            #expect(Self.said(Self.report(source, symbols, relationships, laws: laws, isProduct: true)) == [])
        }

        @Test func `a witness counts for the protocol that asked first, not for one that refines it`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2)]
            let relationships = [
                Self.of("s:3Kit1AV1f", "s:3Kit1AV"),
                Self.conforms("s:3Kit1AV", "s:SQ", "Swift.Equatable"), Self.conforms("s:3Kit1AV", "s:SH", "Swift.Hashable"),
            ]
            let laws = Fleet.Required.Laws(requirements: ["s:SQ": ["f()"], "s:SH": ["f()"]], refinements: ["s:SH": ["s:SQ"]])
            #expect(
                Self.said(Self.report([Self.file: "struct A {\n    func f() -> Int { compute(1) }\n}"], symbols, relationships, laws: laws))
                    == ["A: Swift.Equatable | law |  of Swift.Equatable for A"]
            )
        }

        @Test func `the requirement a witness overrides names its conformance, by the longest protocol that fits`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2)]
            let relationships = [
                Self.of("s:3Kit1AV1f", "s:3Kit1AV"), Self.conforms("s:3Kit1AV", "s:S", "Swift.Short"), Self.conforms("s:3Kit1AV", "s:SH", "Swift.Hashable"),
            ]
            let records = [Self.file: [Self.use("s:3Kit1AV1f", line: 2, roles: .definition, relations: [Self.overrides("s:SH1f")])]]
            #expect(
                Self.said(Self.report([Self.file: "struct A {\n    func f() -> Int { compute(1) }\n}"], symbols, relationships, records: records))
                    == ["A: Swift.Hashable | law |  of Swift.Hashable for A"]
            )
        }

        @Test(arguments: [
            ("static func == (a: <s:3Kit1AV>, b: <s:3Kit1AV>)", "A: Swift.Equatable | law |  of Swift.Equatable for A"),
            ("static func == <B: P>(a: <s:3Kit1AV>, b: <s:3Kit1AV>)", "A: Swift.Equatable | law |  of Swift.Equatable for A"),
            ("static func == (a: <s:3Kit1AV>, b: <s:Si>)", "A.==(_:_:) | example | "),
            ("static var ==", "A.==(_:_:) | example | "),
            (")(", "A.==(_:_:) | example | "),
        ])
        func `an operator on one type is the witness of its protocol, one on two types is not`(signature: Swift.String, owed: Swift.String) {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV2eq", "func.op", "A.==(_:_:)", line: 2, signature: signature)]
            let relationships = [Self.of("s:3Kit1AV2eq", "s:3Kit1AV"), Self.conforms("s:3Kit1AV", "s:SQ", "Swift.Equatable")]
            let source = [Self.file: "struct A {\n    static func == (a: A, b: A) -> Bool { a.code + 1 == b.code }\n}"]
            #expect(Self.said(Self.report(source, symbols, relationships, laws: .init(requirements: ["s:SQ": ["==(_:_:)"]]))) == [owed])
        }

        @Test func `a member of an extension belongs to the type it extends`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2)]
            let relationships: [Compiler.Symbol.Relationship] = [
                .init(kind: "extensionTo", source: "s:e:1", target: "s:3Kit1AV"), Self.of("s:3Kit1AV1f", "s:e:1"), Self.conforms("s:e:1", "s:SH", "Swift.Hashable"),
                .init(kind: "overrides", source: "s:3Kit1AV1f", target: "s:other"),
            ]
            let source = [Self.file: "struct A {}\nextension A { func f() -> Int { compute(1) } }"]
            #expect(
                Self.said(Self.report(source, symbols, relationships, laws: .init(requirements: ["s:SH": ["f()"]]))) == ["A: Swift.Hashable | law |  of Swift.Hashable for A"]
            )
        }

        @Test func `a conformance without a stated name goes by the name of its symbol, else by its identifier`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2), Self.symbol("s:3Kit1PP", "protocol", "P", line: 3)]
            func said(_ identifier: Swift.String) -> [Swift.String] {
                Self.said(
                    Self.report(
                        [Self.file: "struct A {\n    func f() -> Int { compute(1) }\n}\nprotocol P {}"],
                        symbols,
                        [Self.of("s:3Kit1AV1f", "s:3Kit1AV"), Self.conforms("s:3Kit1AV", identifier, "")],
                        laws: .init(suites: ["s:law": [identifier]], requirements: [identifier: ["f()"]])
                    )
                )
            }
            #expect(said("s:3Kit1PP") == ["A: P | law |  of P for A"])
            #expect(said("s:5Other1QP") == ["A: s:5Other1QP | law |  of s:5Other1QP for A"])
        }

        @Test func `a witness of two protocols that do not refine each other owes a law for each, by name`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2), Self.symbol("s:3Kit1AV1g", "method", "A.g()", line: 3)]
            let relationships = [
                Self.of("s:3Kit1AV1f", "s:3Kit1AV"), Self.of("s:3Kit1AV1g", "s:3Kit1AV"), Self.conforms("s:3Kit1AV", "s:SH", "Swift.Hashable"), Self.conforms("s:3Kit1AV", "s:SL", "Swift.Comparable"),
            ]
            let witness = Self.use("s:3Kit1AV1f", line: 2, roles: .definition, relations: [Self.overrides("s:SH1f"), Self.overrides("s:SH1h"), Self.overrides("s:SL1f")])
            #expect(
                Self.said(
                    Self.report(
                        [Self.file: "struct A {\n    func f() -> Int { compute(1) }\n    func g() -> Int { compute(1) }\n}"],
                        symbols,
                        relationships,
                        records: [Self.file: [witness]],
                        laws: .init(requirements: ["s:SH": ["g()"]])
                    )
                ) == ["A: Swift.Comparable | law |  of Swift.Comparable for A", "A: Swift.Hashable | law |  of Swift.Hashable for A"]
            )
        }

        @Test func `the witness of a plain protocol owes an example`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV4text", "property", "A.description", line: 2)]
            let relationships = [Self.of("s:3Kit1AV4text", "s:3Kit1AV"), Self.conforms("s:3Kit1AV", "s:s23CustomStringConvertibleP", "Swift.CustomStringConvertible")]
            #expect(
                Self.said(
                    Self.report(
                        [Self.file: "struct A {\n    var description: String { compute(1) }\n}"],
                        symbols,
                        relationships,
                        laws: .init(requirements: ["s:s23CustomStringConvertibleP": ["description"]])
                    )
                ) == ["A.description | example | "]
            )
        }

        @Test func `what has no name, no target or no folder is left out or has no place`() {
            let outside = "Other/A.swift"
            let report = Self.report(
                [Self.file: "func f() { compute(1) }", outside: "func g() { compute(1) }", "/B.swift": "func h() { compute(1) }"],
                [
                    Self.symbol("s:3Kit1f", "func", "f()", line: 1), Self.symbol("s:3Kit1g", "func", "g()", line: 1, file: outside),
                    Self.symbol("s:3Kit1i", "func", "", line: 1, file: outside), Self.symbol("s:3Kit1h", "func", "h()", line: 1, file: "/B.swift"),
                ]
            )
            #expect(report.obligations.map { "\($0.declaration) at \($0.place)" } == ["g() at ", "f() at \(Self.test)"])
        }

        @Test func `an extension named by two graphs counts once`() {
            let symbols = [Self.symbol("s:3Kit1AV", "struct", "A", line: 1), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2)]
            let extends = Compiler.Symbol.Relationship(kind: "extensionTo", source: "s:e:1", target: "s:3Kit1AV")
            #expect(
                Self.said(
                    Self.report(
                        [Self.file: "struct A {}\nextension A { func f() -> Int { compute(1) } }"],
                        symbols,
                        [extends, extends, Self.of("s:3Kit1AV1f", "s:e:1"), Self.conforms("s:e:1", "s:SH", "Swift.Hashable")],
                        laws: .init(requirements: ["s:SH": ["f()"]])
                    )
                ) == ["A: Swift.Hashable | law |  of Swift.Hashable for A"]
            )
        }

        @Test func `a witness of the package's own protocol is known by the name of the requirement`() {
            let symbols = [
                Self.symbol("s:3Kit1PP", "protocol", "P", line: 1), Self.symbol("s:3Kit1PP1f", "method", "P.`f`()", line: 1),
                Self.symbol("s:3Kit1AV", "struct", "A", line: 2), Self.symbol("s:3Kit1AV1f", "method", "A.f()", line: 3),
            ]
            let relationships = [
                Compiler.Symbol.Relationship(kind: "requirementOf", source: "s:3Kit1PP1f", target: "s:3Kit1PP"), Self.of("s:3Kit1AV1f", "s:3Kit1AV"),
                Self.conforms("s:3Kit1AV", "s:3Kit1PP", "Kit.P"),
            ]
            let source = [Self.file: "protocol P { func `f`() }\nstruct A {\n    func f() -> Int { compute(1) }\n}"]
            #expect(
                Self.said(Self.report(source, symbols, relationships, laws: .init(suites: ["s:law": ["s:3Kit1PP"]]))) == ["A: Kit.P | law |  of Kit.P for A"]
            )
            #expect(Self.said(Self.report(source, symbols, relationships)) == ["A.f() | example | "])
        }
    }
#endif
