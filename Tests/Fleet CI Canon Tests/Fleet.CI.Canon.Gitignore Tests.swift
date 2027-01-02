#if Command
    import Git
    import Fleet
    import Tagged
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_CI_Canon

    extension Fleet.CI.Canon.Gitignore {
        @Suite(.instance)
        struct Test {
            static let terminator = Fleet.CI.Canon.Gitignore.terminator
            static let canon =
                "# CANONICAL\n/*\n!/Sources/\n"
                + Fleet.CI.Canon.Gitignore.Capability.block
                + "\(terminator)\n"

            @Suite
            struct Unit {
                @Test func `the generated marker is recognized`() {
                    let file = Fleet.CI.Canon.Gitignore(Fleet.CI.Canon.Gitignore.Test.canon)
                    #expect(file.isGenerated)
                    #expect(file.generatedPrefix == Fleet.CI.Canon.Gitignore.Test.canon)
                }

                @Test func `a pre canonical file has no generated marker`() {
                    let file = Fleet.CI.Canon.Gitignore(".build/\n")
                    #expect(!file.isGenerated)
                    #expect(file.generatedPrefix == nil)
                }

                @Test func `rendering over a canonical file replaces the complete policy`() throws {
                    let existing = Fleet.CI.Canon.Gitignore(
                        "# OLD\n\(Fleet.CI.Canon.Gitignore.terminator)\nown/\n"
                    )
                    let rendered = try Fleet.CI.Canon.Gitignore.Render(
                        canon: .init(Fleet.CI.Canon.Gitignore.Test.canon)
                    )(over: existing)
                    #expect(rendered == Fleet.CI.Canon.Gitignore.Test.canon)
                }

                @Test func `rendering over no file emits canon whole`() throws {
                    let canon = Fleet.CI.Canon.Gitignore.Test.canon
                    let rendered = try Fleet.CI.Canon.Gitignore.Render(
                        canon: .init(canon)
                    )(over: nil)
                    #expect(rendered == canon)
                }

                @Test func `rendering is idempotent`() throws {
                    let render = try Fleet.CI.Canon.Gitignore.Render(
                        canon: .init(Fleet.CI.Canon.Gitignore.Test.canon)
                    )
                    let once = render(over: nil)
                    let twice = render(over: .init(once))
                    #expect(once == twice)
                }

                @Test func `a Windows text checkout retains its closed admissions`() throws {
                    var canon = ""
                    for character in Fleet.CI.Canon.Gitignore.Test.canon {
                        if character == "\n" { canon.append("\r") }
                        canon.append(character)
                    }
                    let rendered = try Fleet.CI.Canon.Gitignore.Render(
                        canon: .init(canon)
                    )(over: nil)
                    #expect(rendered == canon)
                }
            }

            typealias Class = Fleet.CI.Canon.Gitignore.Class

            @Test func `every class names its own canon document`() {
                #expect(Class.package.canonPath == "canon/gitignore-package.txt")
                for `class` in Class.allCases {
                    #expect(`class`.canonPath == "canon/gitignore-\(`class`.rawValue).txt")
                }
            }

            @Test func `classification authority order is assignment, org, manifest`() {
                #expect(Class.of(repository: .init(owner: "rule-works", name: "rule-codes-rules"), manifest: nil) == .rule)
                #expect(Class.of(repository: .init(owner: "rule-codes", name: ".github"), manifest: nil) == .profile)
                #expect(Class.of(repository: .init(owner: "rule-codes", name: "x"), manifest: "…") == .package)
                #expect(Class.of(repository: .init(owner: "rule-codes", name: "x"), manifest: nil) == .scaffold)
                #expect(Class.of(repository: .init(owner: "rule-forks", name: "x"), manifest: "…") == .fork)
                #expect(Class.of(repository: .init(owner: "rule-interfaces", name: "x"), manifest: "…") == .interface)
                #expect(Class.of(repository: .init(owner: "rule-interfaces", name: "x"), manifest: #"name: "X Generator""#) == .interface)
                #expect(Class.of(repository: .init(owner: "rule-interfaces", name: "x"), manifest: nil) == .scaffold)
                #expect(
                    Class.of(
                        repository: .init(owner: "rule-codes", name: "x"),
                        manifest: #".executableTarget(name: "SVG Generator")"#
                    ) == .generator
                )
                #expect(Class.of(repository: .init(owner: "rule-codes", name: "x"), manifest: #"name: "SVG Generation""#) == .generator)
            }

            @Test func `the repositories that the instance names have the class it gives them`() {
                #expect(
                    Class.assignments == [
                        .init(owner: "rule-law", name: "legal"): .legal,
                        .init(owner: "rule-codes", name: "toolchain-issues"): .reproducers,
                        .init(owner: "rule-works", name: "rule-codes-rules"): .rule,
                    ]
                )
                #expect(Class.of(repository: .init(owner: "rule-law", name: "legal"), manifest: nil) == .legal)
                #expect(Class.of(repository: .init(owner: "rule-codes", name: "toolchain-issues"), manifest: "…") == .reproducers)
            }

            @Test func `a repository without a manifest may have its class by the convention of its name`() {
                #expect(Class.of(repository: .init(owner: "a", name: "dotfiles"), manifest: nil) == .dotfiles)
                #expect(Class.of(repository: .init(owner: "a", name: "skills"), manifest: nil) == .skills)
                #expect(Class.of(repository: .init(owner: "a", name: "Skills"), manifest: nil) == .skills)
                #expect(Class.of(repository: .init(owner: "a", name: "homebrew-tap"), manifest: nil) == .tap)
                #expect(Class.of(repository: .init(owner: "a", name: "skills"), manifest: "…") == .package)
            }

            @Test(arguments: ["coenttb", "rule-codes", "rule-law", "rule-works", "rule-interfaces"])
            func `an account's repository of GitHub files has the profile class`(_ owner: Swift.String) {
                #expect(Class.of(repository: .init(owner: owner, name: ".github"), manifest: nil) == .profile)
            }

            @Suite
            struct `Edge Case` {
                @Test func `a pre canonical file is replaced rather than preserved as a tail`() throws {
                    let rendered = try Fleet.CI.Canon.Gitignore.Render(
                        canon: .init(Fleet.CI.Canon.Gitignore.Test.canon)
                    )(over: .init("\n\nlegacy/\n"))
                    #expect(rendered == Fleet.CI.Canon.Gitignore.Test.canon)
                }

                @Test func `a file ending at the terminator is generated`() {
                    let file = Fleet.CI.Canon.Gitignore(
                        "/*\n\(Fleet.CI.Canon.Gitignore.terminator)"
                    )
                    #expect(file.isGenerated)
                    #expect(file.generatedPrefix?.hasSuffix("\n") == true)
                }

                @Test func `canon without a terminator is refused, not reported`() {
                    #expect(
                        throws: Fleet.CI.Canon.Gitignore.Render.Error
                            .terminatorAbsent
                    ) {
                        try Fleet.CI.Canon.Gitignore.Render(canon: .init("/*\n"))
                    }
                }
            }

            @Test func `the policy vocabulary is closed at three capabilities`() {
                typealias Capability = Fleet.CI.Canon.Gitignore.Capability
                #expect(
                    Capability.allCases.map(\.rawValue) == [
                        "benchmark baseline", "snapshot baseline", "fixture provenance manifest",
                    ]
                )
                #expect(
                    Capability.allCases.map(\.admission) == [
                        "!**/.benchmarks/", "!**/.snapshots/", "!**/Fixtures/MANIFEST.md",
                    ]
                )
            }

            @Test func `a canon without its capability block is refused, and each refusal says what is missing`() {
                typealias Render = Fleet.CI.Canon.Gitignore.Render
                #expect(throws: Render.Error.capabilityBlockAbsent) { try Render(canon: .init("/*\n\(Self.terminator)\n")) }
                #expect(Render.Error.terminatorAbsent.message == "canon has no # ========== END CANONICAL ========== marker")
                #expect(Render.Error.capabilityBlockAbsent.message == "canon has no closed capability admission block")
            }

            @Test func `a leaf is a folder with a name before its suffix`() {
                typealias Nested = Fleet.CI.Canon.Gitignore.Nested
                #expect(["a-app", "a-server", "a-film", "a-cli", "a-web"].allSatisfy(Nested.isLeaf))
                #expect(!["-app", "app", "a-apps", "a", ""].contains(where: Nested.isLeaf))
            }

            @Test func `every nested package has its own policy, and no other folder`() {
                typealias Nested = Fleet.CI.Canon.Gitignore.Nested
                #expect(
                    Nested.policies(declarations: ["Package.swift", "Benchmarks/Package.swift", "Tests/Package.swift", "Tests/A/Package.swift"])
                        == ["Tests/.gitignore": Nested.text, "Benchmarks/.gitignore": Nested.text]
                )
                #expect(Nested.policies(declarations: ["Package.swift"]) == [:])
            }

            @Test func `nested package policy is exact`() {
                #expect(
                    Fleet.CI.Canon.Gitignore.Nested.roots == ["Tests", "Benchmarks"]
                )
                #expect(
                    Fleet.CI.Canon.Gitignore.Nested.text
                        == ".build/\n.swiftpm/\n.benchmarks/\n"
                )
                #expect(
                    Fleet.CI.Canon.Gitignore.Nested.policies(
                        declarations: ["Tests/Package.swift"]
                    ) == ["Tests/.gitignore": ".build/\n.swiftpm/\n.benchmarks/\n"]
                )
            }
        }
    }
#endif
