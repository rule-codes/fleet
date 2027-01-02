#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Fleet_Test_Support
    import Testing

    extension Fleet.Repository.Policy.Index {
        @Suite(.instance)
        struct Test {
            static let repository = Fleet::Fleet.Repository.Slug("rule-codes/core")!

            @Test
            func `a kind of file a library does not track fails validate`() {
                let findings = Fleet.Repository.Policy.Index.findings(
                    in: ["Package.swift", "README.md", "CHANGES", "Sources/Core/Core.swift"],
                    repository: Self.repository,
                    class: "atom"
                )
                let kinds = findings.filter { $0.code == "FILE-KIND-001" }
                #expect(kinds.map(\.refuses) == [true])
            }

            @Test
            func `tool state fails validate and prose alone does not`() {
                let findings = Fleet.Repository.Policy.Index.findings(
                    in: [".swiftpm/xcode/xcshareddata/xcschemes/core.xcscheme", "Notes/notes.md"],
                    repository: Self.repository,
                    class: "product"
                )
                #expect(findings.map(\.code) == ["TOOL-STATE-001", "PROSE-001"])
                #expect(findings.map(\.refuses) == [true, false])
            }

            @Test
            func `a library that tracks only admitted files has no finding`() {
                let findings = Fleet.Repository.Policy.Index.findings(
                    in: ["Package.swift", "README.md", "LICENSE.md", ".gitignore", "Sources/Core/Core.swift"],
                    repository: Self.repository,
                    class: "atom"
                )
                #expect(findings.isEmpty)
            }

            @Test
            func `a name Windows refuses fails validate`() {
                let findings = Fleet.Repository.Policy.Index.findings(in: ["Resources/aux.json"], repository: Self.repository, class: "product")
                #expect(findings.map(\.code) == ["FILE-NAME-001"])
                #expect(findings.map(\.refuses) == [true])
            }

            @Test
            func `a claim in the description or a README names its place`() {
                let findings = Fleet.Repository.Policy.Index.findings(
                    in: ["README.md", "example/Package.swift", "example/README.md", "Sources/Core/Core.swift"],
                    repository: Self.repository,
                    class: "product",
                    description: "Certified by ISO."
                ) { $0 == "README.md" ? nil : "The official Stripe client." }
                #expect(
                    findings.map(\.message) == [
                        "`the description` says `Certified beside ISO`; say what the package implements or is designed to meet.",
                        "`example/README.md` says `official beside Stripe`; say what the package implements or is designed to meet.",
                    ]
                )
                #expect(findings.allSatisfy { $0.code == "CLAIM-001" && !$0.refuses })
            }

            @Test
            func `of a source only its comments quote, and a file of another kind or without text quotes nothing`() {
                let long = "one two three four five six seven eight nine ten eleven"
                let texts: [Git.Path: Swift.String] = [
                    "README.md": "\"\(long)\"", "Sources/A.swift": "let a = \"\(long)\"", "Sources/B.swift": "/// \"\(long)\"", "Resources/c.txt": "\"\(long)\"",
                ]
                let findings = Fleet.Repository.Policy.Index.findings(
                    in: ["README.md", "Resources/c.txt", "Sources/A.swift", "Sources/B.swift", "Sources/D.swift"],
                    repository: .init(owner: "rule-codes", name: "iso-3166-1"),
                    class: "product"
                ) { texts[$0] }
                #expect(findings.map(\.code) == ["QUOTE-001", "QUOTE-001"])
                #expect(findings.map { $0.message.prefix { $0 != " " } } == ["`README.md`", "`Sources/B.swift`"])
            }
        }
    }
#endif
