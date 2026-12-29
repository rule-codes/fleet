#if Command
    import Lint
    import Lint_Place
    import Fleet
    import Fleet_Linter_Catalog
    import Testing

    @Suite(.tested) struct `Fleet.Catalog.Example Tests` {
        static func control(_ license: Lint.Source.Index.License) -> Lint.Rule.Control {
            .init(
                id: "made up",
                source: "let a = 1\n\nlet b = 2",
                path: "Sources/Kit/Kit.swift",
                expectation: .clean,
                license: license,
                files: ["Package.swift": "let c = 3", "Sources/Kit/Other.swift": ""],
                documents: ["README.md", "LICENSE.md"],
                packages: ["Two", "One"],
                repository: .init("json", kind: "composition")
            )
        }

        static func facts(_ license: Lint.Source.Index.License) -> [Swift::String] { Fleet.Catalog.Example(control(license)).facts }

        static func lines(_ controls: [Lint.Rule.Control]) -> [Swift::String] {
            let rule = Lint.Rule(id: "made up", default: .error, controls: controls, observe: { (_: borrowing Lint.Source.Parsed, _) in .init(findings: [], coverage: .measured) })
            return Fleet.Catalog([.enable(rule)]).lines()
        }

        static let rest = [
            "the repository json, a composition", "the document LICENSE.md", "the document README.md", "the nested package One", "the nested package Two",
        ]

        @Test(.tested) func `the facts around an example are its licence, its repository, its documents and its packages`() {
            #expect(Self.facts(.unread) == Self.rest)
            #expect(Self.facts(.absent) == ["no LICENSE file"] + Self.rest)
            #expect(Self.facts(.text("\n  Copyright one\ntwo")) == ["a LICENSE file that begins: Copyright one"] + Self.rest)
            #expect(Self.facts(.text("")) == ["a LICENSE file that begins: "] + Self.rest)
        }

        @Test(.tested) func `the lines of a rule show its example with the files and facts around it`() {
            #expect(
                Self.lines([Self.control(.unread)]) == [
                    "made up (error)", "  in: source", "  rule: not stated: no control of the rule gives a finding to take the sentence from",
                    "  passes, as Sources/Kit/Kit.swift:", "      let a = 1", "", "      let b = 2", "  with Package.swift:", "      let c = 3",
                    "  with Sources/Kit/Other.swift:", "",
                ] + Self.rest.map { "  with \($0)" } + [""]
            )
            let flagged = Lint.Rule.Control(id: "made up", source: "let a = 1", path: "Sources/Kit/Kit.swift", expectation: .findings(1))
            #expect(Self.lines([flagged]).suffix(2) == ["  passes: no example: the rule has no control that expects a clean result", ""])
        }
    }
#endif
