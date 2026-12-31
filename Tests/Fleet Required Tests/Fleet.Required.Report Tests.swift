#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Git
    import Fleet
    import Fleet_Index
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Report Tests` {
        static func report(
            _ source: Swift.String,
            symbols: [(identifier: Swift.String, kind: Swift.String, components: [Swift.String], line: Swift.Int)],
            relationships: [Compiler.Symbol.Relationship] = [],
            laws: Fleet.Required.Laws = .init(),
            access: Swift.String = "public",
            isProduct: Swift.Bool = false
        ) -> Fleet.Required.Report {
            let file = "Sources/Kit/A.swift"
            let graph = Compiler.Symbol.Graph(
                module: "Kit",
                symbols: symbols.map {
                    .init(
                        identifier: $0.identifier,
                        kind: $0.kind,
                        components: $0.components,
                        access: access,
                        declaration: "",
                        location: "file:///kit/\(file)",
                        line: .init(exactly: $0.line) ?? 0
                    )
                },
                relationships: relationships
            )
            let input = Fleet.Required.Input(
                root: "/kit",
                targets: [.init(name: "Kit", directory: "Sources/Kit")],
                graphs: [graph],
                sources: [file: source],
                tests: [:],
                records: [:],
                isProduct: isProduct
            )
            return .init(input, laws: laws)
        }

        static func owed(_ body: Swift.String, of type: Swift.String) -> [Fleet.Required.Kind] {
            report(
                "extension A {\n    var made: \(type) { \(body) }\n}",
                symbols: [("s:3Kit1AV4made", "property", ["A", "made"], 2)]
            ).obligations.map(\.kind)
        }

        @Test(arguments: [
            ("B.Wrapper<Self>", "B.Wrapper(self)"),
            ("B.Hex.Wrapper<Wrapped>", "Kit.B.Hex.Wrapper(self.wrapped)"),
            ("Span", "return Span(span)"),
            ("Span", "@_lifetime(copy self) get { Span(self) }"),
            ("some View", "Tag.Element(for: Self.self)"),
            ("some View", "Tag.Element(for: Self.self) { Empty() }"),
        ])
        func `a property that only builds its type or a lower element owes nothing`(type: Swift.String, body: Swift.String) {
            #expect(Self.owed(body, of: type) == [])
        }

        @Test(arguments: [
            ("B.Wrapper<Self>", "B.Wrapper(self.wrapped.reversed())"),
            ("B.Wrapper<Self>", "B.Wrapper(self, limit: 10)"),
            ("B.Wrapper<Self>", "B.Other(self)"),
            ("Int", "compute(self)"),
            ("Int", "Int.random(in: range)"),
            ("some View", "Tag.Element(for: Self.self).value(self.value)"),
            ("some View", "Tag.Element(for: Self.self) { Text(value) }"),
        ])
        func `a property that does more than wrap still owes an example`(type: Swift.String, body: Swift.String) {
            #expect(Self.owed(body, of: type) == [.example])
        }

        static func called(_ signature: Swift.String, _ body: Swift.String) -> [Fleet.Required.Kind] {
            report(
                "extension A {\n    func callAsFunction\(signature) -> some View { \(body) }\n}",
                symbols: [("s:3Kit1AV4call", "method", ["A", "callAsFunction(_:)"], 2)]
            ).obligations.map(\.kind)
        }

        @Test func `a method that only puts its content into a lower element owes nothing`() {
            #expect(Self.called("(@Builder _ content: () -> some View)", "Tag.Element(for: Self.self) { content() }") == [])
        }

        @Test func `a method that changes its value, or drops its content, still owes an example`() {
            #expect(Self.called("(_ value: Int)", "Tag.Element(value + 1)") == [.example])
            #expect(Self.called("(_ value: Int)", "Tag.Element(value)") == [])
            #expect(Self.called("(_ content: () -> some View)", "Tag.Element(for: Self.self)") == [.example])
        }

        static func requirement(suites: [Swift.String: Swift.Set<Swift.String>]) -> [Fleet.Required.Kind] {
            report(
                "protocol P {\n    var made: Int { get }\n}",
                symbols: [("s:3Kit1PP", "protocol", ["P"], 1), ("s:3Kit1PP4made", "property", ["P", "made"], 2)],
                relationships: [.init(kind: "requirementOf", source: "s:3Kit1PP4made", target: "s:3Kit1PP")],
                laws: .init(suites: suites)
            ).obligations.map(\.kind)
        }

        @Test func `a protocol's requirement owes a law where a suite of the protocol exists, else an example`() {
            #expect(Self.requirement(suites: [:]) == [.example])
            #expect(Self.requirement(suites: ["s:3Kit4lawsyyF": ["s:3Kit1PP"]]) == [.law])
        }

        @Test func `a requirement of a protocol that draws owes nothing without a suite, as its conformers are compared whole`() {
            let owed = Self.report(
                "protocol View {\n    var body: Int { get }\n}",
                symbols: [("s:3Kit4ViewP", "protocol", ["View"], 1), ("s:3Kit4ViewP4body", "property", ["View", "body"], 2)],
                relationships: [.init(kind: "requirementOf", source: "s:3Kit4ViewP4body", target: "s:3Kit4ViewP")]
            )
            #expect(owed.obligations.map(\.kind) == [])
        }

        @Test(arguments: [("Sources/Kit/Store.swift", true), ("Sources/Kit/Other.swift", false)])
        func `a contract's requirement is met by the tests of a file that implements it, and by no other`(file: Swift.String, implements: Swift.Bool) {
            let contract = "Sources/Kit/A.swift"
            let test = file.replacing("Sources/Kit", with: "Tests/Kit Tests").replacing(".swift", with: " Tests.swift")
            let graph = Compiler.Symbol.Graph(
                module: "Kit",
                symbols: [
                    .init(identifier: "s:3Kit1PP", kind: "protocol", components: ["P"], declaration: "", location: "file:///kit/\(contract)", line: 1),
                    .init(identifier: "s:3Kit1PP4sign", kind: "method", components: ["P", "sign()"], declaration: "", location: "file:///kit/\(contract)", line: 2),
                    .init(identifier: "s:3Kit5StoreV", kind: "struct", components: ["Store"], declaration: "", location: "file:///kit/Sources/Kit/Store.swift", line: 1),
                ],
                relationships: [
                    .init(kind: "requirementOf", source: "s:3Kit1PP4sign", target: "s:3Kit1PP"),
                    .init(kind: "conformsTo", source: "s:3Kit5StoreV", target: "s:3Kit1PP", fallback: "Kit.P"),
                ]
            )
            let input = Fleet.Required.Input(
                root: "/kit",
                targets: [.init(name: "Kit", directory: "Sources/Kit")],
                graphs: [graph],
                sources: [contract: "protocol P {\n    func sign()\n}", "Sources/Kit/Store.swift": "struct Store: P {}", "Sources/Kit/Other.swift": ""],
                tests: [test: "@Test func signs() { #expect(true) }"],
                records: [test: [.init(symbol: .init(kind: .function, name: "sign()", identifier: "s:3Kit1PP4sign"), roles: .reference, line: 1)]]
            )
            let state = Fleet.Required.Report(input, laws: .init()).obligations.first { $0.declaration == "P.sign()" }?.state
            if case .met = state { #expect(implements) } else { #expect(!implements) }
        }

        static func conformer(
            _ witness: Swift.String = "var status: Int { code + 1 }",
            to protocol: Swift.String,
            suites: [Swift.String: Swift.Set<Swift.String>] = [:]
        ) -> [Fleet.Required.Kind] {
            report(
                "struct A {\n    \(witness)\n}",
                symbols: [
                    ("s:3Kit1AV", "struct", ["A"], 1),
                    ("s:3Kit1AV6status", "method", ["A", witness.hasPrefix("init") ? "init(_:)" : "status(_:)"], 2),
                ],
                relationships: [
                    .init(kind: "memberOf", source: "s:3Kit1AV6status", target: "s:3Kit1AV"),
                    .init(kind: "conformsTo", source: "s:3Kit1AV", target: `protocol`, fallback: "Other.Law"),
                ],
                laws: .init(suites: suites, requirements: [`protocol`: ["status(_:)", "init(_:)"]])
            ).obligations.map(\.kind)
        }

        @Test func `a conformance without a law suite owes an example of its witness, with one the law`() {
            #expect(Self.conformer(to: "s:5Other3LawP") == [.example])
            #expect(Self.conformer(to: "s:5Other3LawP", suites: ["s:3Kit4lawsyyF": ["s:5Other3LawP"]]) == [.law])
            #expect(Self.conformer(to: "s:SH") == [.law])
        }

        @Test(arguments: [
            "func status(_ error: Error) -> Self { .unavailable }",
            "func status(_ value: Int) -> Int { store.status(value) }",
            "init(_ error: Failure) { self = .unavailable }",
        ])
        func `a one-line witness of a conformance without a suite owes nothing`(witness: Swift.String) {
            #expect(Self.conformer(witness, to: "s:5Other3LawP") == [])
        }

        @Test(arguments: [
            "func status(_ value: Int) -> Int { store.status(value + 1) }",
            "func status(_ value: Int) -> Int { store.status(limit) }",
        ])
        func `a witness that does more than hand over still owes an example`(witness: Swift.String) {
            #expect(Self.conformer(witness, to: "s:5Other3LawP") == [.example])
        }

        @Test func `the body of a conformance without a suite is asked through the type, another witness of it by itself`() {
            let body = Self.report(
                "struct A {\n    var body: Int {\n        code + 1\n    }\n}",
                symbols: [("s:3Kit1AV", "struct", ["A"], 1), ("s:3Kit1AV4body", "property", ["A", "body"], 2)],
                relationships: [
                    .init(kind: "memberOf", source: "s:3Kit1AV4body", target: "s:3Kit1AV"),
                    .init(kind: "conformsTo", source: "s:3Kit1AV", target: "s:5Other3LawP", fallback: "Other.Law"),
                ],
                laws: .init(requirements: ["s:5Other3LawP": ["body"]])
            )
            #expect(body.obligations.map(\.detail) == [", through the type"])
        }

        static func forwarder(_ body: Swift.String, isProduct: Swift.Bool) -> [Fleet.Required.Kind] {
            report(
                "extension A {\n    func install(_ database: Database) { \(body) }\n}",
                symbols: [("s:3Kit1AV7install", "method", ["A", "install(_:)"], 2)],
                isProduct: isProduct
            ).obligations.map(\.kind)
        }

        @Test(arguments: [true, false])
        func `a one-line forwarder owes nothing, and an example when it decides`(isProduct: Swift.Bool) {
            #expect(Self.forwarder("try await migrator(for: Database.self).migrate(database)", isProduct: isProduct) == [])
            #expect(Self.forwarder("migrator(limit: 3).migrate(database)", isProduct: isProduct) == [.example])
        }

        static func filter(_ signature: Swift.String, isProduct: Swift.Bool) -> [Fleet.Required.Kind] {
            report(
                "extension A {\n    \(signature) { self.where { $0.owner.eq(member.owner) } }\n}",
                symbols: [("s:3Kit1AV2of", "method", ["A", "of(_:)"], 2)],
                access: "package",
                isProduct: isProduct
            ).obligations.map(\.kind)
        }

        @Test func `a package-internal one-line query filter owes nothing in a product`() {
            #expect(Self.filter("package func of(_ member: Member) -> Self", isProduct: true) == [])
        }

        @Test func `a filter on two parameters owes its example`() {
            #expect(Self.filter("package func of(_ member: Member, _ other: Member) -> Self", isProduct: true) == [.example])
        }
    }
#endif
