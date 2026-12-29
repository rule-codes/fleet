#if Command
    import Lint
    import Lint_Place
    import Linter_Rule_Rules
    import Fleet
    import Rule_Linter_Rule_Architecture
    import Rule_Linter_Rule_Manifest
    import Rule_Linter_Rule_Naming
    import Rule_Linter_Rule_SQL
    import Testing

    @testable import Fleet_Linter_Catalog

    extension Fleet.Catalog {
        @Suite(.tested) struct Test {
            @Suite(.tested) struct Unit {}
            @Suite(.tested) struct `Edge Case` {}
            @Suite(.tested) struct Integration {}
        }
    }

    extension Fleet.Catalog.Test {
        static let layers: [Swift::String: Fleet.Kind] = [
            "rule-codes/byte": .atom,
            "rule-codes/lint": .atom,
            "rule-codes/ietf-rfc-3339": .standard,
            "rule-codes/json": .composition,
            "rule-codes/rule": .control,
        ]

        static let repositories: [Swift::String] = layers.keys.sorted()

        static func bundle(for repository: Swift::String) -> [Lint.Rule.Configuration] {
            let slug = Fleet.Repository.Slug(repository)
            let coordinate = slug.flatMap { Fleet.Repository.Coordinate($0, kind: layers[repository]) }
            let standing = Fleet.Repository.Standing(kind: layers[repository]?.name ?? "")
            return Lint.Rule.Bundle.rule.located(in: coordinate, standing: standing)
        }

        static let unstated: Swift::Set<Swift::String> = []

        static let unexampled: Swift::Set<Swift::String> = [
            "malformed suppression directive", "redundant refinement", "unchecked sendable categorization",
            "unchecked sendable noncopyable",
        ]

        static func entry(_ id: Swift::String, in repository: Swift::String = "rule-codes/byte") -> Fleet.Catalog.Entry? {
            Fleet.Catalog(bundle(for: repository)).entries.first { $0.id.underlying == id }
        }
    }

    extension Fleet.Catalog.Test.Integration {
        @Test(.tested, arguments: Fleet.Catalog.Test.repositories)
        func `every rule of the bundle of a package of each layer is in the catalog once`(repository: Swift::String) {
            let bundle = Fleet.Catalog.Test.bundle(for: repository)
            let catalog = Fleet.Catalog(bundle)
            let enabled = bundle.filter { $0.mode == .enabled }.map(\.rule.id.underlying)
            #expect(!enabled.isEmpty)
            #expect(catalog.entries.map(\.id.underlying) == enabled.sorted())
            #expect(Swift::Set(enabled).count == enabled.count)
        }

        @Test(.tested, arguments: Fleet.Catalog.Test.repositories)
        func `every rule of the bundle is printed with its id at the head of its lines`(repository: Swift::String) {
            let bundle = Fleet.Catalog.Test.bundle(for: repository)
            let lines = Fleet.Catalog(bundle).lines()
            for configuration in bundle where configuration.mode == .enabled {
                let id = configuration.rule.id.underlying
                let severity = configuration.severity ?? configuration.rule.severity.default
                #expect(lines.count { $0.hasPrefix("\(id) (\(severity))") } == 1, "\(id)")
            }
        }

        @Test(.tested, arguments: Fleet.Catalog.Test.repositories)
        func `a rule that applies has a statement and an example unless it is known to carry none`(
            repository: Swift::String
        ) {
            let catalog = Fleet.Catalog(Fleet.Catalog.Test.bundle(for: repository))
            for entry in catalog.entries where entry.applies {
                let id = entry.id.underlying
                if entry.statement?.isEmpty ?? true {
                    #expect(Fleet.Catalog.Test.unstated.contains(id), "\(id) has no statement")
                }
                if entry.examples.isEmpty {
                    #expect(Fleet.Catalog.Test.unexampled.contains(id), "\(id) has no example")
                }
                #expect(!entry.kinds.isEmpty, "\(id) names no kind of file")
                #expect(entry.written.isSubset(of: entry.kinds), "\(id)")
            }
        }

        @Test(.tested, arguments: Fleet.Catalog.Test.repositories)
        func `a kind of file keeps the rules that give findings in it, its own first`(repository: Swift::String) {
            let catalog = Fleet.Catalog(Fleet.Catalog.Test.bundle(for: repository))
            for kind in Fleet.Source.Kind.allCases {
                let kept = catalog.entries(for: kind)
                #expect(!kept.isEmpty)
                #expect(kept.count < catalog.entries.count)
                #expect(kept.allSatisfy { $0.kinds.contains(kind) })
                let heads = catalog.lines(for: kind).filter { !$0.hasPrefix(" ") && !$0.hasPrefix("==") && !$0.isEmpty }
                let own = kept.filter { $0.written.contains(kind) }.count
                #expect(heads.count == kept.count)
                #expect(catalog.summary(of: "bundle", for: kind).contains("\(kept.count) of \(catalog.entries.count) rules"))
                #expect(catalog.summary(of: "bundle", for: kind).contains("the \(own) written for one"))
            }
            let manifest = catalog.entries(for: .manifest).filter { $0.written.contains(.manifest) }.map(\.id.underlying)
            #expect(manifest.contains("path dependency"))
            #expect(!manifest.contains("variable named impl"))
            let test = catalog.entries(for: .test).map(\.id.underlying)
            #expect(test.contains("test file suffix"))
            #expect(!test.contains("untyped throws"))
            #expect(!test.contains("fatal error outside tests"))
            #expect(!test.contains("path dependency"))
        }

        @Test(.tested, arguments: Fleet.Catalog.Test.repositories)
        func `the short form gives each rule of the kinds one line, those written for them first`(repository: Swift::String) {
            let catalog = Fleet.Catalog(Fleet.Catalog.Test.bundle(for: repository))
            for kinds in [[], [.source], [.source, .test]] as [[Fleet.Source.Kind]] {
                let asked = kinds.isEmpty ? Fleet.Source.Kind.allCases : kinds
                let kept = catalog.entries.filter { $0.applies && !$0.kinds.isDisjoint(with: asked) }
                let lines = catalog.brief(of: "bundle", for: kinds)
                let rules = lines.dropFirst().filter { !$0.isEmpty && !$0.hasPrefix("== ") }
                #expect(lines.first?.hasPrefix("bundle bundle: \(kept.count) of \(catalog.entries.count) rules") == true)
                #expect(rules.sorted() == kept.map(\.brief).sorted())
                #expect(rules.allSatisfy { !$0.contains(where: \.isNewline) })
                let own = kept.filter { !$0.written.isDisjoint(with: asked) }
                #expect(Swift::Set(rules.prefix(own.count)) == Swift::Set(own.map(\.brief)))
            }
        }

        @Test(.tested)
        func `a rule placed in a layer does not apply in a repository outside the layers`() {
            #expect(Fleet.Catalog.Test.entry("libc import in composition", in: "rule-codes/rule")?.applies == false)
            #expect(Fleet.Catalog.Test.entry("libc import in composition", in: "rule-codes/json")?.applies == true)
            let lines = Fleet.Catalog(Fleet.Catalog.Test.bundle(for: "rule-codes/rule")).lines()
            let head = lines.firstIndex { $0.hasPrefix("libc import in composition (") }
            #expect(head.map { lines[$0 + 1].hasPrefix("  not in this repository") } == true)
        }
    }

    extension Fleet.Catalog.Test.Unit {
        @Test(.tested)
        func `the statement is the first sentence of the rule's own message, and the citation its place`() {
            let entry = Fleet.Catalog.Test.entry("variable named impl")
            #expect(entry?.message?.hasPrefix("[variable named impl] [API-NAME-012]: do not bind") == true)
            #expect(entry?.citation == "[API-NAME-012]")
            #expect(entry?.statement == "do not bind a local as `impl` or `_impl` — it hides the type's identity.")
            #expect(entry?.severity == .error)
        }

        @Test(.tested)
        func `the example is a control of the rule that it passes`() {
            let entry = Fleet.Catalog.Test.entry("variable named impl")
            #expect(
                entry?.examples.first
                    == .init(path: "Sources/Naming Core/ImplementationBinding.swift", source: "let implementation = make()")
            )
            let controls = Lint.Rule.`variable named impl`.controls.filter { $0.expectation == .clean }.map(\.source)
            #expect(entry?.examples.map(\.source) == controls)
        }

        @Test(.tested)
        func `the lines of a rule are its head, its kinds, its statement and its example`() {
            let lines = Fleet.Catalog([.enable(.`variable named impl`)]).lines()
            #expect(
                lines == [
                    "variable named impl (warning) [API-NAME-012]",
                    "  in: manifest, source, test",
                    "  rule: do not bind a local as `impl` or `_impl` — it hides the type's identity.",
                    "  seen: every variable bound as `impl` or `_impl`; parameters and longer names are passed over",
                    "  passes, as Sources/Naming Core/ImplementationBinding.swift:",
                    "      let implementation = make()",
                    "",
                ]
            )
        }

        @Test(.tested)
        func `the summary of a list counts its rules`() {
            #expect(Fleet.Catalog([.enable(.`variable named impl`), .enable(.`nested tag`)]).summary(of: "rule") == "bundle rule: 2 rules")
        }

        @Test(.tested)
        func `the short form of a rule is its id, its severity and its statement`() {
            #expect(
                Fleet.Catalog([.enable(.`variable named impl`)]).brief(of: "rule", for: [.source, .test]) == [
                    "bundle rule: 1 of 1 rules give findings in a source or test file",
                    "",
                    "== 1 rules written for a source file",
                    "",
                    "variable named impl (warning): do not bind a local as `impl` or `_impl` — it hides the type's identity.",
                ]
            )
        }

        @Test(
            .tested,
            arguments: [
                ("Package.swift", Fleet.Source.Kind.manifest),
                ("/workspace/swift-byte/Package.swift", .manifest),
                ("Package@swift-6.2.swift", .manifest),
                ("Sources/Byte/Byte.swift", .source),
                ("Controls/Value.swift", .source),
                ("Sources/Package/Package.Product.swift", .source),
                ("Tests/Byte Tests/Byte Tests.swift", .test),
                ("Tests/Support/Package.swift", .manifest),
                ("/", .source),
            ]
        )
        func `the kind of a file is read from its path`(path: Swift::String, kind: Fleet.Source.Kind) {
            #expect(Fleet.Catalog.kind(of: Path::Path(stringLiteral: path)) == kind)
        }

        @Test(.tested)
        func `a file moved to another kind keeps its place under the other root`() {
            typealias Catalog = Fleet.Catalog
            #expect(Catalog.relocating("Sources/Naming Core/Value.swift", to: .test) == "Tests/Naming Core/Value.swift")
            #expect(
                Catalog.relocating("Tests/Naming Tests/Value Tests.swift", to: .source) == "Sources/Naming Tests/Value Tests.swift"
            )
            #expect(Catalog.relocating("Controls/Value.swift", to: .test) == "Tests/Controls/Value.swift")
            #expect(Catalog.relocating("Sources/Naming Core/Value.swift", to: .manifest) == "Package.swift")
            #expect(Catalog.relocating("Sources/Naming Core/Value.swift", to: .source) == "Sources/Naming Core/Value.swift")
            #expect(Catalog.relocating("Package.swift", to: .source).map(Catalog.kind) == .source)
            #expect(Catalog.relocating("Package.swift", to: .test).map(Catalog.kind) == .test)
        }

        @Test(.tested)
        func `a request names a bundle and at most one kind of file`() throws {
            typealias Request = Fleet.Catalog.Request
            #expect(try Request(arguments: ["rule"]) == .init(bundle: "rule"))
            #expect(try Request(arguments: ["product", "test"]) == .init(bundle: "product", kinds: [.test]))
            #expect(try Request(arguments: ["rule", "brief"]) == .init(bundle: "rule", brief: true))
            #expect(
                try Request(arguments: ["rule", "source", "test", "brief"]) == .init(bundle: "rule", kinds: [.source, .test], brief: true)
            )
            #expect(
                Request.usage
                    == "usage: --catalog <bundle> [manifest | source | test], or --catalog <bundle> [manifest | source | test]... brief"
            )
            #expect(throws: Fleet.Error.self) { _ = try Request(arguments: ["rule", "source", "test"]) }
            #expect(throws: Fleet.Error.self) { _ = try Request(arguments: []) }
            #expect(throws: Fleet.Error.self) { _ = try Request(arguments: ["rule", "test", "more"]) }
            #expect {
                _ = try Request(arguments: ["rule", "header"])
            } throws: { error in
                "\(error)".hasPrefix("unknown kind of file 'header'; usage:")
            }
        }
    }

    extension Fleet.Catalog.Test.`Edge Case` {
        @Test(.tested)
        func `a control that passes only for where it is comes after one that passes for what it is`() {
            let entry = Fleet.Catalog.Test.entry("diagnostic message format")
            #expect(entry?.examples.first?.source.contains("[try_optional] [API-ERR-001]: prefer typed throws") == true)
            #expect(entry?.examples.last?.path == "Sources/Controls/Helper.swift")
        }

        @Test(.tested)
        func `a rule's plain control comes before its exemption when the rule lists it first`() {
            let entry = Fleet.Catalog.Test.entry("path dependency")
            #expect(entry?.examples.first?.path == "Package.swift")
            #expect(entry?.examples.first?.source.contains("path:") == false)
            #expect(entry?.examples.dropFirst().contains { $0.path == "Tests/Package.swift" } == true)
        }

        @Test(.tested)
        func `a disabled rule is not in the catalog`() {
            let catalog = Fleet.Catalog([.disable(.`variable named impl`), .enable(.`nested tag`)])
            #expect(catalog.entries.map(\.id.underlying) == ["nested tag"])
        }

        @Test(.tested)
        func `a rule whose examples give no finding is listed with the statement of its definition`() {
            let entry = Fleet.Catalog.Test.entry("unnamed product trait")
            #expect(entry?.statement == Lint.Rule.`unnamed product trait`.definition?.statement)
            #expect(entry?.kinds == [.manifest])
        }

        @Test(
            .tested,
            arguments: [
                ("One thing. Another thing.", "One thing."),
                ("bare `throws` erases the error type", "bare `throws` erases the error type"),
                ("use a name (e.g. `walk.files()`). **Default**: refactor.", "use a name (e.g. `walk.files()`)."),
                ("write `a. B` (see X. Y) i.e. this. Then that.", "write `a. B` (see X. Y) i.e. this."),
                ("`UInt8.ascii` is gone. use `Byte`", "`UInt8.ascii` is gone. use `Byte`"),
            ]
        )
        func `a sentence ends at a full stop outside code, parentheses and abbreviations`(
            text: Swift::String,
            sentence: Swift::String
        ) {
            #expect(Fleet.Catalog.Entry.sentence(text) == sentence)
        }
    }

    extension Fleet.Catalog.Test.Integration {
        @Test(.tested)
        func `a rule with a definition is listed with its statement and what its detector sees, also behind a wrapper`() {
            let rule = Lint.Rule.`reduced fetch`
            let catalog = Fleet.Catalog([.enable(rule)].`skipping deprecated`)
            #expect(catalog.entries.map(\.statement) == [rule.definition?.statement])
            #expect(catalog.lines().contains("  seen: " + (rule.definition?.check.sees ?? "nothing")))
        }

        @Test(.tested, arguments: [("w3c-referrer-policy", "standard", true), ("byte", "atom", false)])
        func `a rule on one kind of repository applies in the list of that kind only`(name: Swift::String, kind: Swift::String, applies: Swift::Bool) {
            let repository = Lint.Place.Repository(name, kind: kind, namespaces: [])
            let located = Fleet.Catalog([.enable(.`standard type path`)].`skipping deprecated`, in: repository)
            #expect(located.entries.map(\.applies) == [applies])
            #expect(located.lines().contains { $0.contains("not in this repository") } == !applies)
        }
    }

    extension Fleet.Catalog.Test {
        static let wanted = Guidance.Rule<Lint.Place>(
            "wanted thing",
            statement: "A thing is made once.",
            reason: nil,
            basis: .judgement(nil),
            fix: "Make it once.",
            applies: .directory("Sources"),
            check: .wanted(issue: "rule-codes/Issues#1"),
            examples: [
                .breach("twice", at: "Sources/Kit/Kit.swift", "let a = 1\nlet a = 1"),
                .passes("once", at: "Sources/Kit/Kit.swift", "let a = 1"),
            ]
        )
    }

    extension Fleet.Catalog.Test.Unit {
        @Test(.tested)
        func `a rule whose check is wanted is listed with its state and gives no findings`() {
            let catalog = Fleet.Catalog([], stated: [Fleet.Catalog.Test.wanted])
            #expect(catalog.entries.map(\.wanted) == ["rule-codes/Issues#1"])
            #expect(catalog.entries(for: .source).isEmpty)
            #expect(catalog.summary(of: "rule") == "bundle rule: 1 rules; 1 of them give no findings: their check is wanted")
            #expect(catalog.summary(of: "rule", for: .source).hasPrefix("bundle rule: 0 of 1 rules give findings"))
            for lines in [catalog.lines(), catalog.lines(for: .source)] {
                #expect(lines.contains("  check: wanted in rule-codes/Issues#1; gives no findings"))
                #expect(lines.contains("  fix: Make it once."))
            }
            #expect(catalog.brief(of: "rule") == ["bundle rule: 0 of 1 rules give findings in a manifest or source or test file"])
        }

        @Test(.tested)
        func `the rules whose check is wanted are listed for the kinds of file they apply to`() {
            let definitions = [Fleet.Catalog.Test.wanted]
            #expect(
                Fleet.Catalog.waiting(definitions, for: [.source]) == [
                    "## Rules whose check is wanted", "",
                    "- wanted thing: A thing is made once.",
                    "  Fix: Make it once.",
                    "  Check wanted: rule-codes/Issues#1",
                ]
            )
            #expect(Fleet.Catalog.waiting(definitions, for: [.manifest]).isEmpty)
        }
    }
#endif
