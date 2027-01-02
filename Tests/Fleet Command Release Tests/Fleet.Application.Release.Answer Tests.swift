#if Command
    import Fleet
    @testable import Fleet_Composition
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Release.Answer Tests` {
        typealias Release = Fleet.Application.Release

        static func package(
            _ name: Swift.String,
            taking takes: Swift.Set<Swift.String> = [],
            at version: Version.Semantic = .init(major: 0, minor: 1, patch: 4),
            _ change: Release.Change = .none
        ) -> Release.Candidate {
            .init(name: name, version: version, takes: takes, change: change)
        }

        static func versions(
            _ packages: [Release.Candidate],
            showing shown: Swift.Set<Swift.String>
        ) throws -> [Swift.String: Swift.String] {
            let answers = try Release.Answer.answers(for: packages) { package, taken in
                shown.contains("\(package) \(taken)") ? .shown("it shows \(taken)") : .hidden
            }
            return answers.reduce(into: [:]) { $0[$1.name] = $1.version?.description ?? "" }
        }

        @Test
        func `a break takes the next middle number, another change the next last one, and no change none`() throws {
            let versions = try Self.versions([Self.package("a", .breaking("")), Self.package("b", .other("")), Self.package("c")], showing: [])
            #expect(versions == ["a": "0.2.0", "b": "0.1.5", "c": ""])
        }

        @Test
        func `from 1.0.0 a break takes the next first number`() throws {
            let version = Version.Semantic(major: 1, minor: 2, patch: 3)
            let versions = try Self.versions([Self.package("a", at: version, .breaking("")), Self.package("b", at: version, .other(""))], showing: [])
            #expect(versions == ["a": "2.0.0", "b": "1.2.4"])
        }

        @Test
        func `a version that no version follows is named as one that cannot be decided`() throws {
            let greatest = Version.Semantic(major: .init(.max), minor: .init(.max), patch: .init(.max))
            for change in [Release.Change.breaking("why"), .other("why")] {
                let answers = try Release.Answer.answers(for: [Self.package("a", at: greatest, change)]) { _, _ in .hidden }
                #expect(answers.map(\.version) == [nil])
                #expect(answers.map(\.line) == ["a\t\(greatest)\tcannot be decided: no version follows\twhy"])
            }
        }

        @Test
        func `in a chain of three the break stops at the first that does not show it`() throws {
            let chain = [Self.package("c", taking: ["b"]), Self.package("b", taking: ["a"]), Self.package("a", .breaking(""))]
            #expect(try Self.versions(chain, showing: []) == ["a": "0.2.0", "b": "0.1.5", "c": ""])
        }

        @Test
        func `in a chain of three the break runs to the top where each shows the one beneath`() throws {
            let chain = [Self.package("c", taking: ["b"]), Self.package("b", taking: ["a"]), Self.package("a", .breaking(""))]
            #expect(try Self.versions(chain, showing: ["b a", "c b"]) == ["a": "0.2.0", "b": "0.2.0", "c": "0.2.0"])
        }

        @Test
        func `a package that takes two broken ones moves once, as far as the farther asks`() throws {
            let packages = [Self.package("a", .breaking("")), Self.package("b", .breaking("")), Self.package("c", taking: ["a", "b"], .other(""))]
            #expect(try Self.versions(packages, showing: ["c b"])["c"] == "0.2.0")
            #expect(try Self.versions(packages, showing: [])["c"] == "0.1.5")
        }

        @Test
        func `what cannot be read is named with its reason, and so is what takes it`() throws {
            let answers = try Release.Answer.answers(
                for: [Self.package("a", .unread("census has not compared it")), Self.package("b", taking: ["a"]), Self.package("c", taking: ["d"]), Self.package("d", .breaking(""))]
            ) { _, _ in .unread("no record") }
            #expect(answers.map(\.name) == ["a", "d", "b", "c"])
            #expect(answers.map(\.step) == [.unread, .middle, .unread, .unread])
            #expect(answers[0].reason == "census has not compared it")
            #expect(answers[2].reason == "a, which it takes, cannot be decided")
            #expect(answers[3].reason == "d breaks, and no record")
        }

        @Test
        func `a package takes what its manifest names, also behind a condition`() {
            let manifest = """
                let package = Package(
                    name: "top",
                    dependencies: [.package(url: "https://github.com/rule-codes/Low.git", branch: "main"), .package(path: "../near")]
                )
                #if os(Windows)
                    package.dependencies.append(.package(url: "https://github.com/rule-interfaces/other", from: "0.1.0"))
                #endif
                """
            #expect(Release.Next.takes(in: manifest) == ["rule-codes/low", "rule-interfaces/other"])
        }

        @Test
        func `packages that take each other are refused`() {
            #expect(throws: Fleet::Fleet.Error.self) {
                try Self.versions([Self.package("a", taking: ["b"]), Self.package("b", taking: ["a"])], showing: [])
            }
        }

        static func shown(
            _ declaration: Swift.String,
            named name: Swift.String = "Top.value",
            conformances: [Swift.String] = [],
            import reach: Fleet::Fleet.Composition.Imported.Reach = .shown,
            beneath symbols: [Release.Record.Symbol] = [.init(module: "Low", kind: "struct", name: "Low", declaration: "struct Low", conformances: [])]
        ) -> Release.Relation {
            Release.Shown(
                records: [
                    "low": .init(head: "", symbols: symbols),
                    "top": .init(
                        head: "",
                        symbols: [
                            .init(module: "Top", kind: "struct", name: "Top", declaration: "struct Top<Element>", conformances: conformances),
                            .init(module: "Top", kind: "property", name: name, declaration: declaration, conformances: []),
                        ]
                    ),
                ],
                modules: [:],
                imports: ["top": [.init(module: "Low", reach: reach)], "low": []],
                takes: ["top": ["low"], "low": []]
            )
            .relation(of: "top", to: "low")
        }

        @Test
        func `a package shows one beneath it by a type, an extension, a conformance or a re-export`() {
            #expect(Self.shown("var value: [Low.Part] { get }") == .shown("its Top.value shows Low"))
            #expect(Self.shown("var value: Int { get }", named: "Low.value") == .shown("its Low.value shows Low"))
            #expect(Self.shown("var value: Int { get }", conformances: ["Low.Protocol"]) == .shown("its Top conforms to Low.Protocol"))
            #expect(Self.shown("var value: Int { get }", import: .exported) == .shown("it re-exports low"))
        }

        @Test
        func `a package that imports one for itself, or names it nowhere in public, shows none of it`() {
            #expect(Self.shown("var value: Low { get }", import: .hidden) == .hidden)
            #expect(Self.shown("var value: Int { get }") == .hidden)
            let generic = Release.Record.Symbol(module: "Low", kind: "struct", name: "Element", declaration: "struct Element", conformances: [])
            #expect(Self.shown("var value: Element { get }", beneath: [generic]) == .hidden)
        }

        static func symbol(_ module: Swift.String, _ name: Swift.String, _ declaration: Swift.String, conformances: [Swift.String] = []) -> Release.Record.Symbol {
            .init(module: module, kind: "struct", name: name, declaration: declaration, conformances: conformances)
        }

        static func fleet(
            imports: [Swift.String: [(Swift.String, Fleet::Fleet.Composition.Imported.Reach)]],
            records: [Swift.String: [Release.Record.Symbol]] = [:]
        ) -> Release.Shown {
            .init(
                records: records.mapValues { .init(head: "", symbols: $0) },
                modules: ["Low": "low", "Middle": "middle", "Top": "top"],
                imports: imports.mapValues { $0.map { .init(module: $0.0, reach: $0.1) } },
                takes: ["top": ["middle"], "middle": ["low"]]
            )
        }

        @Test
        func `a re-export reaches through each package between, and an unknown module or the package itself is passed over`() {
            let fleet = Self.fleet(imports: ["top": [("Middle", .exported), ("Glibc", .exported), ("Top", .exported)], "middle": [("Low", .exported), ("Top", .exported)]])
            #expect(fleet.exports(of: "top") == ["middle", "low"])
            #expect(fleet.exports(of: "low") == [])
            #expect(fleet.beneath("top") == ["middle", "low"])
            #expect(fleet.relation(of: "top", to: "low") == .shown("it re-exports low"))
        }

        @Test
        func `a package without sources or a record is not decided, and one is shown through another that re-exports it`() {
            #expect(Self.fleet(imports: [:]).relation(of: "top", to: "low") == .unread("the sources of top were not read"))
            let imports: [Swift.String: [(Swift.String, Fleet::Fleet.Composition.Imported.Reach)]] = ["top": [("Middle", .shown)], "middle": [("Low", .exported)]]
            let top = Self.symbol("Top", "Top", "struct Top { let low: Low }")
            #expect(Self.fleet(imports: imports).relation(of: "top", to: "low") == .unread("census has no interface record of top, which imports low publicly"))
            #expect(Self.fleet(imports: imports, records: ["top": [top]]).relation(of: "top", to: "low") == .unread("census has no interface record of low, which top imports publicly"))
            let low = [Self.symbol("Low", "Low", "struct Low")]
            #expect(Self.fleet(imports: imports, records: ["top": [top], "low": low]).relation(of: "top", to: "low") == .shown("its Top shows Low"))
            let two = Self.fleet(imports: imports, records: ["top": [top], "low": low, "middle": [Self.symbol("Middle", "Low", "struct Low")]])
            #expect(two.relation(of: "top", to: "low") == .unread("Top shows Low, a name low, middle has too"))
        }

        @Test
        func `a name is looked up from the innermost scope out, and a conformance to another module shows nothing`() {
            let imports: [Swift.String: [(Swift.String, Fleet::Fleet.Composition.Imported.Reach)]] = ["top": [("Low", .shown)]]
            func relation(_ top: Release.Record.Symbol) -> Release.Relation {
                Self.fleet(imports: imports, records: ["top": [top], "low": [Self.symbol("Low", "Low", "struct Low"), Self.symbol("Low", "Low.Part", "struct Part")]]).relation(of: "top", to: "low")
            }
            #expect(relation(Self.symbol("Top", "Low.Part.value", "var value: Int")) == .shown("its Low.Part.value shows Low"))
            #expect(relation(Self.symbol("Top", "Top.part", "func part() -> Part")) == .hidden)
            #expect(relation(Self.symbol("Top", "Top", "struct Top", conformances: ["Swift.Sendable where A: B", "Low.Part where A: B"])) == .shown("its Top conforms to Low.Part"))
            #expect(relation(Self.symbol("Top", "Top", "struct Top", conformances: ["", "Swift.Sendable"])) == .hidden)
        }

        @Test
        func `a declaration names its types, without the members, the texts and the lower-case words in it`() {
            func chains(_ declaration: Swift.String) -> [[Swift.String]] { Self.symbol("", "", declaration).chains }
            #expect(chains("func a(_ b: Low.Part, c: [Top_2]) -> `Any`") == [["Low", "Part"], ["Top_2"], ["Any"]])
            #expect(chains("var a: Low = .First + \"In Text\"") == [["Low"]])
            #expect(chains("") == [])
        }

        @Test
        func `the parameters of a generic type are its own names, and the bounds are not`() {
            func generics(_ declaration: Swift.String) -> Swift.Set<Swift.String> { Self.symbol("", "", declaration).generics }
            #expect(generics("struct A<B, each C, let d: Int> where B: Low<E>") == ["B", "C", "d"])
            #expect(generics("struct A") == [])
            #expect(generics("func a(_ b: C<D>)") == [])
            #expect(generics("var a: C<D>") == [])
            #expect(Self.symbol("", "Top.part(of: Low.Part)", "").path == ["Top", "part"])
            #expect(Self.symbol("", "(_:)", "").path == [])
        }

        @Test
        func `a record holds the symbols of the package's modules, and not those of its manifest`() throws {
            let symbol = #"{"module": "Low", "kind": "struct", "name": "Low", "declaration": "struct Low", "conformances": ["Swift.Sendable", "Low.Kind"]}"#
            let record = try Release.Record(#"{"head": "a1", "symbols": [\#(symbol), {"module": "Package.swift", "kind": "var", "name": "package"}]}"#, of: "rule-codes/low")
            #expect(record.head == "a1")
            #expect(record.symbols.map(\.name) == ["Low"])
            #expect(record.symbols.first?.conformances == ["Swift.Sendable", "Low.Kind"])
        }

        @Test
        func `a bare name Swift has too is not decided`() {
            let string = Release.Record.Symbol(module: "Low", kind: "enum", name: "String", declaration: "enum String", conformances: [])
            let part = Release.Record.Symbol(module: "Low", kind: "struct", name: "String.Part", declaration: "struct Part", conformances: [])
            guard case .unread(let reason) = Self.shown("var value: String { get }", beneath: [string, part]) else {
                Issue.record("String was decided")
                return
            }
            #expect(reason == "Top.value shows String, a name Swift has too")
            #expect(Self.shown("var value: String.Part { get }", beneath: [string, part]) == .shown("its Top.value shows String.Part"))
        }
    }
#endif
