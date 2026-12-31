#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Git
    import Fleet
    import Compiler_Symbol_Index
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Need Tests` {
        typealias Kit = `Fleet.Required.Package Tests`

        static func states(
            _ source: Swift.String,
            _ symbols: [Compiler.Symbol],
            _ relationships: [Compiler.Symbol.Relationship] = [],
            test: Swift.String,
            uses: [Compiler.Symbol.Index.Occurrence],
            laws: Fleet.Required.Laws = .init()
        ) -> [Swift.String] {
            Kit.states(Kit.report([Kit.file: source], symbols, relationships, tests: [Kit.test: test], records: [Kit.test: uses], laws: laws))
        }

        @Test func `an example is met by a test that calls it and expects something`() {
            let symbols = [Kit.symbol("s:3Kit1f", "func", "f()", line: 1)]
            let source = "func f() { compute(1) }"
            let uses = [Kit.use("s:3Kit1f", line: 1)]
            #expect(Self.states(source, symbols, test: "@Test func one() { #expect(f() == 1) }", uses: uses) == ["met by one"])
            #expect(Self.states(source, symbols, test: "@Test func one() { f() }", uses: uses) == ["unmet"])
            #expect(Self.states(source, symbols, test: "@Test func one() { #expect(f() == 1) }", uses: []) == ["unmet"])
            #expect(Self.states(source, symbols, test: "@Test func one() { #expect(true) }\nf()", uses: [Kit.use("s:3Kit1f", line: 2)]) == ["unmet"])
        }

        @Test func `a test in the file of another source meets it elsewhere`() {
            let report = Kit.report(
                [Kit.file: "func f() { compute(1) }", "Sources/Kit/B.swift": ""],
                [Kit.symbol("s:3Kit1f", "func", "f()", line: 1)],
                tests: ["Tests/Kit Tests/B Tests.swift": "@Test func one() { #expect(f() == 1) }"],
                records: ["Tests/Kit Tests/B Tests.swift": [Kit.use("s:3Kit1f", line: 1)]]
            )
            #expect(Kit.states(report) == ["elsewhere by one"])
            #expect(report.obligations.map(\.place) == [Kit.test])
        }

        @Test func `the live tests of a file are its own tests too`() {
            let live = "Tests/Kit Live Tests/A Tests.swift"
            let report = Kit.report(
                [Kit.file: "func f() { compute(1) }"],
                [Kit.symbol("s:3Kit1f", "func", "f()", line: 1)],
                tests: [live: "@Test func one() { #expect(f() == 1) }"],
                records: [live: [Kit.use("s:3Kit1f", line: 1)]]
            )
            #expect(Kit.states(report) == ["met by one"])
            #expect(report.strays == [])
        }

        @Test func `a setter is met by a test that writes it, not by one that reads it`() {
            let symbols = [Kit.symbol("s:3Kit1a", "var", "a", line: 1)]
            let source = "var a: Int { get { b } set { b = newValue } }"
            let test = "@Test func one() { a = 1; #expect(a == 1) }"
            #expect(Self.states(source, symbols, test: test, uses: [Kit.use("s:3Kit1a", line: 1)]) == ["unmet"])
            #expect(Self.states(source, symbols, test: test, uses: [Kit.use("s:3Kit1a", line: 1, roles: [.reference, .write])]) == ["met by one"])
        }

        @Test func `a refusing initializer is met by a test that names nil`() {
            let symbols = [Kit.symbol("s:3Kit1AVi", "init", "A.init(_:)", line: 1)]
            let source = "extension A { init?(_ b: Int) { guard b > 0 else { return nil }; self.b = b } }"
            let uses = [Kit.use("s:3Kit1AVi", line: 1)]
            #expect(Self.states(source, symbols, test: "@Test func one() { #expect(A(1) != nil) }", uses: uses) == ["met by one", "met by one"])
            #expect(Self.states(source, symbols, test: "@Test func one() { #expect(A(1)?.b == 1) }", uses: uses) == ["met by one", "unmet"])
        }

        @Test func `a deinitializer is met by a test that uses its type or a member of it`() {
            let symbols = [Kit.symbol("s:3Kit1AC", "class", "A", line: 1), Kit.symbol("s:3Kit1ACfd", "deinit", "A.deinit", line: 1), Kit.symbol("s:3Kit1f", "func", "f()", line: 2)]
            let relationships = [Kit.of("s:3Kit1ACfd", "s:3Kit1AC")]
            func state(_ identifier: Swift.String) -> Swift.String? {
                Self.states("class A { deinit { close() } }\nfunc f() {}", symbols, relationships, test: "@Test func one() { #expect(true) }", uses: [Kit.use(identifier, line: 1)]).first
            }
            #expect(state("s:3Kit1AC") == "met by one")
            #expect(state("s:3Kit1ACfd") == "met by one")
            #expect(state("s:3Kit1ACmade") == "met by one")
            #expect(state("s:3Kit1f") == "unmet")
        }

        static let cases = [
            Kit.symbol("s:3Kit1EO", "enum", "E", line: 1), Kit.symbol("s:3Kit1EO1a", "enum.case", "E.a", line: 1), Kit.symbol("s:3Kit1EO1b", "enum.case", "E.b", line: 1),
        ]

        @Test func `a list of cases is met by every case, or by allCases of that type`() {
            let relationships = [Kit.of("s:3Kit1EO1a", "s:3Kit1EO"), Kit.of("s:3Kit1EO1b", "s:3Kit1EO"), Kit.conforms("s:3Kit1EO", "s:SL", "Swift.Comparable")]
            func states(_ uses: [Compiler.Symbol.Index.Occurrence]) -> [Swift.String] {
                Self.states("enum E { case a, b }", Self.cases, relationships, test: "@Test func one() { #expect(true) }", uses: uses)
            }
            #expect(states([Kit.use("s:3Kit1EO1a", line: 1), Kit.use("s:3Kit1EO1b", line: 1)]) == ["met by one"])
            #expect(states([Kit.use("s:3Kit1EO1a", line: 1)]) == ["unmet"])
            #expect(states([Kit.use("s:3Kit1EO", line: 1), Kit.use("s:s8allCases", "allCases", line: 1)]) == ["met by one"])
            #expect(states([Kit.use("s:s8allCases", "allCases", line: 1)]) == ["unmet"])
        }

        @Test func `a list of constants is met only by every one of them`() {
            let symbols = [Kit.symbol("s:3Kit1a", "var", "a", line: 1), Kit.symbol("s:3Kit1b", "var", "b", line: 2)]
            func states(_ uses: [Compiler.Symbol.Index.Occurrence]) -> [Swift.String] {
                Self.states("let a = 1\nlet b = 2", symbols, test: "@Test func one() { #expect(true) }", uses: uses)
            }
            #expect(states([Kit.use("s:3Kit1a", line: 1), Kit.use("s:3Kit1b", line: 1)]) == ["met by one"])
            #expect(states([Kit.use("s:3Kit1a", line: 1), Kit.use("s:s8allCases", "allCases", line: 1)]) == ["unmet"])
        }

        static let thrown = [
            Kit.symbol("s:3Kit1EO", "enum", "E", line: 1), Kit.symbol("s:3Kit1EO4late", "enum.case", "E.late", line: 1),
            Kit.symbol("s:3Kit1f", "func", "f()", line: 2, signature: "func f() throws(<s:3Kit1EO>)"), Kit.symbol("s:3Kit1g", "func", "g()", line: 3),
        ]

        @Test func `a refusal is met by a test that names the case and calls what throws`() {
            let relationships = [Kit.of("s:3Kit1EO4late", "s:3Kit1EO"), Kit.conforms("s:3Kit1EO", "s:s5ErrorP", "Swift.Error")]
            func state(_ identifiers: Swift.String...) -> Swift.String? {
                Self.states(
                    "enum E: Error { case late }\nfunc f() throws(E) {}\nfunc g() {}",
                    Self.thrown,
                    relationships,
                    test: "@Test func one() { #expect(true) }",
                    uses: identifiers.map { Kit.use($0, line: 1) }
                ).first
            }
            #expect(state("s:3Kit1EO4late", "s:3Kit1f") == "met by one")
            #expect(state("s:3Kit1f") == "unmet")
            #expect(state("s:3Kit1EO4late", "s:3Kit1g") == "unmet")
            #expect(state("s:3Kit1EO4late", "s:5Other4callyyF") == "met by one")
            #expect(state("s:3Kit1EO4late", "s:5Other4callV") == "unmet")
        }

        @Test func `a refusal may be tested beside the call that throws, in another file`() {
            let other = "Sources/Kit/B.swift"
            let test = "Tests/Kit Tests/B Tests.swift"
            let report = Kit.report(
                [Kit.file: "enum E: Error { case late }", other: "func f() throws(E) {}"],
                [
                    Kit.symbol("s:3Kit1EO", "enum", "E", line: 1), Kit.symbol("s:3Kit1EO4late", "enum.case", "E.late", line: 1),
                    Kit.symbol("s:3Kit1f", "func", "f()", line: 1, file: other, signature: "func f() throws(<s:3Kit1EO>)"),
                ],
                [Kit.of("s:3Kit1EO4late", "s:3Kit1EO"), Kit.conforms("s:3Kit1EO", "s:s5ErrorP", "Swift.Error")],
                tests: [test: "@Test func one() { #expect(true) }"],
                records: [test: [Kit.use("s:3Kit1EO4late", line: 1), Kit.use("s:3Kit1f", line: 1)]]
            )
            #expect(Kit.states(report) == ["met by one"])
        }

        @Test func `a refusal of a contract is met beside a type that implements the call that throws it`() {
            let store = "Sources/Kit/Store.swift"
            let test = "Tests/Kit Tests/Store Tests.swift"
            let report = Kit.report(
                [Kit.file: "enum E: Error { case late }\nprotocol P { func sign() throws(E) }", store: "struct Store: P { func sign() throws(E) {} }"],
                [
                    Kit.symbol("s:3Kit1EO", "enum", "E", line: 1), Kit.symbol("s:3Kit1EO4late", "enum.case", "E.late", line: 1),
                    Kit.symbol("s:3Kit1PP", "protocol", "P", line: 2),
                    Kit.symbol("s:3Kit1PP4sign", "method", "P.sign()", line: 2, declaration: "func sign() throws(Kit.E)", signature: "func sign() throws(<s:3Kit1EO>)"),
                    Kit.symbol("s:3Kit5StoreV", "struct", "Store", line: 1, file: store),
                ],
                [
                    Kit.of("s:3Kit1EO4late", "s:3Kit1EO"), Kit.conforms("s:3Kit1EO", "s:s5ErrorP", "Swift.Error"),
                    .init(kind: "requirementOf", source: "s:3Kit1PP4sign", target: "s:3Kit1PP"), Kit.conforms("s:3Kit5StoreV", "s:3Kit1PP", "Kit.P"),
                ],
                tests: [test: "@Test func one() { #expect(true) }"],
                records: [test: [Kit.use("s:3Kit1EO4late", line: 1), Kit.use("s:3Kit1PP4sign", line: 1)]]
            )
            #expect(Kit.states(report) == ["met by one"])
            #expect(report.strays == [])
        }

        static let hashed = [Kit.symbol("s:3Kit1AV", "struct", "A", line: 1), Kit.symbol("s:3Kit1AV1f", "method", "A.f()", line: 2)]

        static func covered(_ conformance: Swift.String, _ name: Swift.String, suite: Swift.String, uses: [Swift.String], words: [Swift.String] = []) -> [Swift.String] {
            states(
                "struct A {\n    func f() -> Int { compute(1) }\n}",
                hashed,
                [Kit.of("s:3Kit1AV1f", "s:3Kit1AV"), Kit.conforms("s:3Kit1AV", conformance, name)],
                test: "@Test func one() { #expect(true) }",
                uses: uses.map { Kit.use($0, line: 1) } + words.map { Kit.use("s:5Other\($0)", $0, line: 1) },
                laws: .init(suites: ["s:4Laws3runyyF": [suite]], requirements: [conformance: ["f()"]])
            )
        }

        @Test func `a law is met by its suite, run on the type`() {
            #expect(Self.covered("s:SH", "Swift.Hashable", suite: "s:SH", uses: ["s:4Laws3runyyF", "s:3Kit1AV"]) == ["met by one"])
            #expect(Self.covered("s:SH", "Swift.Hashable", suite: "s:SH", uses: ["s:4Laws3runyyF"]) == ["unmet"])
            #expect(Self.covered("s:SH", "Swift.Hashable", suite: "s:SL", uses: ["s:4Laws3runyyF", "s:3Kit1AV"]) == ["unmet"])
        }

        @Test func `an iterator is covered by the suite of its sequence`() {
            #expect(Self.covered("s:St", "Swift.IteratorProtocol", suite: "s:ST", uses: ["s:4Laws3runyyF", "s:3Kit1AV"]) == ["met by one"])
            #expect(Self.covered("s:St", "Swift.IteratorProtocol", suite: "s:SH", uses: ["s:4Laws3runyyF", "s:3Kit1AV"]) == ["unmet"])
            #expect(Self.covered("s:St", "Swift.IteratorProtocol", suite: "s:ST", uses: ["s:4Laws3runyyF"]) == ["unmet"])
        }

        @Test func `an iterator inside its sequence is covered by a test of the sequence`() {
            let states = Self.states(
                "struct S {\n    struct I {\n        func next() -> Int { compute(1) }\n    }\n}",
                [Kit.symbol("s:3Kit1SV", "struct", "S", line: 1), Kit.symbol("s:3Kit1IV", "struct", "S.I", line: 2), Kit.symbol("s:3Kit1IV4next", "method", "S.I.next()", line: 3)],
                [Kit.of("s:3Kit1IV", "s:3Kit1SV"), Kit.of("s:3Kit1IV4next", "s:3Kit1IV"), Kit.conforms("s:3Kit1IV", "s:St", "Swift.IteratorProtocol")],
                test: "@Test func one() { #expect(true) }",
                uses: [Kit.use("s:4Laws3runyyF", line: 1), Kit.use("s:3Kit1SV", line: 1)],
                laws: .init(suites: ["s:4Laws3runyyF": ["s:ST"]], requirements: ["s:St": ["next()"]])
            )
            #expect(states == ["met by one"])
        }

        @Test func `a round trip is met by its suite, or by a test that writes and reads the type`() {
            func covered(_ uses: [Swift.String], _ words: [Swift.String]) -> [Swift.String] {
                Self.covered("s:5Other7CodableP", "Other.Codable", suite: "s:5Other7CodableP", uses: uses, words: words)
            }
            #expect(covered(["s:4Laws3runyyF", "s:3Kit1AV"], []) == ["met by one"])
            #expect(covered(["s:3Kit1AV"], ["encode", "decode"]) == ["met by one"])
            #expect(covered(["s:3Kit1AV"], ["encode"]) == ["unmet"])
            #expect(covered(["s:3Kit1AV"], ["decode"]) == ["unmet"])
            #expect(covered([], ["encode", "decode"]) == ["unmet"])
        }

        @Test func `a snapshot is met by a test that compares the whole`() {
            func covered(_ test: Swift.String, _ identifier: Swift.String) -> [Swift.String] {
                Self.states(
                    "struct A {\n    var body: Int { compute(1) }\n}",
                    [Self.hashed[0], Kit.symbol("s:3Kit1AV4body", "property", "A.body", line: 2)],
                    [Kit.of("s:3Kit1AV4body", "s:3Kit1AV"), Kit.conforms("s:3Kit1AV", "s:5Other4ViewP", "Other.View")],
                    test: test,
                    uses: [Kit.use(identifier, line: 1)],
                    laws: .init(requirements: ["s:5Other4ViewP": ["body"]])
                )
            }
            #expect(covered("@Test func one() { #expect(text == \"whole\") }", "s:3Kit1AV") == ["met by one"])
            #expect(covered("@Test func one() { #expect(text == \"whole\") }", "s:3Kit1AV4init") == ["met by one"])
            #expect(covered("@Test func one() { #expect(text == whole) }", "s:3Kit1AV") == ["unmet"])
            #expect(covered("@Test func one() { #expect(text == \"whole\") }", "s:3Kit1BV") == ["unmet"])
        }

        @Test func `what a helper of the tests uses, expects and refuses counts for the test that calls it`() throws {
            let report = Kit.report(
                [Kit.file: "extension A {\n    init?(_ b: Int) { guard b > 0 else { return nil }; self.b = b }\n}"],
                [Kit.symbol("s:3Kit1AVi", "init", "A.init(_:)", line: 2)],
                tests: [Kit.test: "@Test func one() { check(0) }\nfunc check(_ b: Int) {\n    #expect(A(b) == nil)\n    #expect(text == \"whole\")\n    check(b)\n}"],
                records: [
                    Kit.test: [
                        Kit.use("s:5Tests5check", "check(_:)", line: 1), Kit.use("s:5Tests5check", "check(_:)", line: 2, roles: .definition),
                        Kit.use("s:3Kit1AVi", "init(_:)", line: 3), Kit.use("s:5Tests5check", "check(_:)", line: 5),
                    ]
                ]
            )
            #expect(Kit.states(report) == ["met by one", "met by one"])
            let test = try #require(report.tests.first)
            #expect(report.tests.count == 1)
            #expect(test.uses == ["s:3Kit1AVi"])
            #expect(test.words == ["check", "init"])
            #expect(test.expects && test.refuses && test.compares)
        }

        @Test func `a law suite in the sources is read like a helper`() {
            let report = Kit.report(
                [Kit.file: "func law() -> Bool {\n    f()\n}\nfunc f() { compute(1) }"],
                [Kit.symbol("s:3Kit1f", "func", "f()", line: 4)],
                tests: [Kit.test: "@Test func one() { #expect(law()) }"],
                records: [
                    Kit.test: [Kit.use("s:3Kit3lawyyF", "law()", line: 1)],
                    Kit.file: [Kit.use("s:3Kit3lawyyF", "law()", line: 1, roles: .definition), Kit.use("s:3Kit1f", "f()", line: 2)],
                ],
                laws: .init(suites: ["s:3Kit3lawyyF": []])
            )
            #expect(Kit.states(report) == ["met by one"])
        }

        static func contract(_ store: Swift.String, _ member: Compiler.Symbol, _ relationships: [Compiler.Symbol.Relationship], records: [Compiler.Symbol.Index.Occurrence] = []) -> [Swift.String] {
            let file = "Sources/Kit/Store.swift"
            let test = "Tests/Kit Tests/Store Tests.swift"
            let answer = Kit.use("s:3Kit1AV4sign", line: 4, roles: .definition, relations: [Kit.overrides("s:3Kit1CO1PP4sign")])
            return Kit.states(
                Kit.report(
                    [Kit.file: "enum C {\n    protocol P { func sign() }\n}\nstruct A { func sign() { compute(1) } }", file: store],
                    [
                        Kit.symbol("s:3Kit1CO", "enum", "C", line: 1), Kit.symbol("s:3Kit1CO1PP", "protocol", "C.P", line: 2),
                        Kit.symbol("s:3Kit1CO1PP4sign", "method", "C.P.sign()", line: 2), Kit.symbol("s:3Kit1AV", "struct", "A", line: 4),
                        Kit.symbol("s:3Kit1AV4sign", "method", "A.sign()", line: 4), member,
                    ],
                    [
                        .init(kind: "requirementOf", source: "s:3Kit1CO1PP4sign", target: "s:3Kit1CO1PP"), Kit.of("s:3Kit1CO1PP", "s:3Kit1CO"),
                        Kit.of("s:3Kit1AV4sign", "s:3Kit1AV"), Kit.conforms("s:3Kit1AV", "s:3Kit1CO1PP", "Kit.C.P"),
                    ] + relationships,
                    tests: [test: "@Test func one() { #expect(true) }"],
                    records: [Kit.file: [answer], file: records, test: [Kit.use("s:3Kit1CO1PP4sign", line: 1), Kit.use(member.identifier, line: 1)]]
                )
            )
        }

        @Test func `a contract is implemented where its witness stands, or an initializer of the type around it`() {
            let file = "Sources/Kit/Store.swift"
            let sign = Kit.symbol("s:3Kit5StoreV4sign", "method", "Store.sign()", line: 1, access: "internal", file: file)
            let source = "extension Store { func sign() { compute(1) } }"
            #expect(Self.contract(source, sign, []) == ["elsewhere by one"])
            #expect(
                Self.contract(source, sign, [], records: [Kit.use(sign.identifier, line: 1, roles: .definition, relations: [Kit.overrides("s:3Kit1CO1PP4sign")])]) == ["met by one"]
            )
            let made = Kit.symbol("s:3Kit1COi", "init", "C.init(store:)", line: 1, access: "internal", file: file)
            #expect(Self.contract("extension C { init(store: Int) { compute(1) } }", made, [Kit.of(made.identifier, "s:3Kit1CO")]) == ["met by one"])
            #expect(Self.contract("extension C { init(store: Int) { compute(1) } }", made, [Kit.of(made.identifier, "s:3Kit1DO")]) == ["elsewhere by one"])
        }

        @Test func `a requirement that a type answers owes nothing of its own`() {
            let witness = Kit.use("s:3Kit1AV4sign", line: 2, roles: .definition, relations: [Kit.overrides("s:3Kit1PP4sign")])
            let report = Kit.report(
                [Kit.file: "protocol P { func sign() }\nstruct A { func sign() {} }"],
                [Kit.symbol("s:3Kit1PP", "protocol", "P", line: 1), Kit.symbol("s:3Kit1PP4sign", "method", "P.sign()", line: 1)],
                [.init(kind: "requirementOf", source: "s:3Kit1PP4sign", target: "s:3Kit1PP")],
                tests: [Kit.test: "@Test func one() { #expect(true) }"],
                records: [Kit.file: [witness], Kit.test: [Kit.use("s:3Kit1AV4sign", line: 1)]]
            )
            #expect(Kit.states(report) == [])
        }

        @Test func `a refusal of an error declared elsewhere, or that no contract throws, is asked beside its own file only`() {
            let store = "Sources/Kit/Store.swift"
            let test = "Tests/Kit Tests/Store Tests.swift"
            func states(_ thrown: Swift.String, _ symbols: [Compiler.Symbol]) -> [Swift.String] {
                Kit.states(
                    Kit.report(
                        [Kit.file: "enum E: Error { case late }\nprotocol P { func sign() throws }", store: "struct Store: P {}"],
                        symbols + [
                            Kit.symbol("s:3Kit1EO4late", "enum.case", "E.late", line: 1), Kit.symbol("s:3Kit1PP", "protocol", "P", line: 2),
                            Kit.symbol("s:3Kit1PP4sign", "method", "P.sign()", line: 2, access: "internal", declaration: thrown),
                            Kit.symbol("s:3Kit5StoreV", "struct", "Store", line: 1, file: store),
                        ],
                        [
                            Kit.of("s:3Kit1EO4late", "s:3Kit1EO"), Kit.conforms("s:3Kit1EO", "s:s5ErrorP", "Swift.Error"),
                            .init(kind: "requirementOf", source: "s:3Kit1PP4sign", target: "s:3Kit1PP"), Kit.conforms("s:3Kit5StoreV", "s:3Kit1PP", "Kit.P"),
                        ],
                        tests: [test: "@Test func one() { #expect(true) }"],
                        records: [test: [Kit.use("s:3Kit1EO4late", line: 1), Kit.use("s:5Other4callyyF", line: 1)]]
                    )
                )
            }
            let error = [Kit.symbol("s:3Kit1EO", "enum", "E", line: 1)]
            #expect(states("func sign() throws(Kit.E)", error) == ["met by one"])
            #expect(states("func sign() throws(Kit.F)", error) == ["elsewhere by one"])
            #expect(states("func sign() throws()", error) == ["elsewhere by one"])
            #expect(states("func sign() throws", error) == ["elsewhere by one"])
            #expect(states("func sign() throws(Kit.E)", []) == ["elsewhere by one"])
        }

        @Test func `a test file without records or without a path holds no test, and a name without a declaration no helper`() {
            let source = "func law() -> Bool { true }\nfunc other() {}"
            let report = Kit.report(
                [Kit.file: source],
                [],
                tests: [Kit.test: "@Test func one() { helper() }", "Tests/Kit Tests/B Tests.swift": "@Test func two() {}", "/C Tests.swift": "@Test func three() {}"],
                records: [
                    Kit.test: [
                        Kit.use("s:5Tests6helper", "helper()", line: 1), Kit.use("s:5Tests6helper", "helper()", line: 9, roles: .definition),
                        Kit.use("s:5Tests4made", "made()", line: 1, roles: [.definition, .implicit]), Kit.use("s:3Kit5other", "other()", line: 1),
                    ],
                    "/C Tests.swift": [],
                    Kit.file: [Kit.use("s:3Kit3law", "law()", line: 1, roles: .definition), Kit.use("s:3Kit5other", "other()", line: 2, roles: .definition)],
                ],
                laws: .init(suites: ["s:3Kit3law": []])
            )
            #expect(report.tests.map(\.name) == ["one"])
            #expect(report.tests.map(\.uses) == [["s:3Kit5other"]])
        }

        @Test func `a call of the requirement counts for its witness when the type's conformance is known`() {
            func states(_ relationships: [Compiler.Symbol.Relationship]) -> [Swift.String] {
                Kit.states(
                    Kit.report(
                        [Kit.file: "struct A {\n    func f() -> Int { compute(1) }\n}"],
                        Self.hashed,
                        [Kit.of("s:3Kit1AV1f", "s:3Kit1AV")] + relationships,
                        tests: [Kit.test: "@Test func one() { #expect(true) }"],
                        records: [
                            Kit.file: [Kit.use("s:3Kit1AV1f", line: 2, roles: .definition, relations: [Kit.overrides("s:5Other3LawP1f")])],
                            Kit.test: [Kit.use("s:5Other3LawP1f", line: 1)],
                        ]
                    )
                )
            }
            #expect(states([Kit.conforms("s:3Kit1AV", "s:5Other3LawP", "Other.Law")]) == ["met by one"])
            #expect(states([]) == ["unmet"])
        }
    }
#endif
