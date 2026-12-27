#if Command
    import Git
    import JSON
    import Rule
    import Rule_Source_Policy
    import Source_Profile
    import Testing
    import Version

    extension Rule.Source.Policy {
        @Suite
        struct Pinned {
            private let policy = Rule.Source.Policy.current

            @Test
            func `every pinned engine names its release, its toolchain, its output's form and its executable`() {
                for engine in policy.engines {
                    #expect(!engine.revision.value.isEmpty)
                    #expect(!engine.toolchain.isEmpty)
                    #expect(!engine.schema.isEmpty)
                    #expect(!engine.executable.name.isEmpty)
                }
            }

            @Test
            func `a pin is written as its version or its branch`() throws {
                #expect("\(Engine.Pin.release(.init(major: 0, minor: 65, patch: 1)))" == "0.65.1")
                #expect("\(Engine.Pin.branch("main"))" == "main")
            }

            @Test
            func `a platform is named by its system and its processor`() {
                #expect(Platform.allCases.map(\.token) == ["linux-x86_64", "macos-arm64"])
                #if os(Linux) && arch(x86_64)
                    #expect(Platform.host == .linuxX86_64)
                #elseif os(macOS) && arch(arm64)
                    #expect(Platform.host == .macOSARM64)
                #else
                    #expect(Platform.host == nil)
                #endif
            }

            @Test
            func `a repository has the negative controls stated for it, by path, and another has none`() throws {
                #expect(policy.negativeControls.allSatisfy { $0.findings > 0 })
                let linter = policy.controls(negativeFor: .init(owner: "rule-codes", name: "linter"))
                let path: Git.Path = "Tests/Fixtures/runner-controls/error/Sources/Naming Core/ImplBinding.swift"
                #expect(Swift.Array(linter.keys) == [path])
                let control = try #require(linter[path])
                #expect(control.identity == "rule-codes/linter:\(path)")
                #expect(control.rule == .init(engine: .init("swift-linter"), token: "variable named impl"))
                #expect(control.findings == 1)
                let cursor = policy.controls(negativeFor: .init(owner: "rule-codes", name: "cursor"))
                #expect(cursor.count == 6)
                #expect(cursor.values.filter { $0.findings == 2 }.count == 2)
                #expect(cursor.values.allSatisfy { $0.rule == .init(engine: .init("swift-format"), token: "format") })
                #expect(policy.controls(negativeFor: .init(owner: "rule-codes", name: "rule")).isEmpty)
            }

            @Test
            func `a document's digest is the SHA-256 of its text`() {
                let document = Document(path: "a.txt", contents: "abc", schema: "text")
                #expect(document.digest == .init("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
            }

            @Test
            func `SwiftLint corrects every rule but the two whose correction is wrong`() {
                let lasting = Swift.Set(policy.lint.rules).subtracting(policy.lint.correctable)
                #expect(lasting.map(\.token).sorted() == ["redundant_nil_coalescing", "syntactic_sugar"])
                #expect(policy.lint.rules.map(\.token) == policy.lint.rules.map(\.token).sorted())
                #expect(Rule.Source.Policy.followedRules == ["no_xctest_import": "xctest import"])
            }

            @Test
            func `the formatter's configuration is indented JSON with the fleet's layout, and the linter's is one line`() throws {
                let text = policy.format.document.contents
                #expect(text.hasPrefix("{\n"))
                #expect(text.hasSuffix("}\n"))
                let format = try #require(try JSON.parse(text).dictionary)
                #expect(try Swift.Int(json: #require(format["lineLength"])) == 200)
                #expect(try Swift.Int(json: #require(format["indentation"]?.dictionary?["spaces"])) == 4)
                #expect(try Swift.Int(json: #require(format["maximumBlankLines"])) == 1)
                let settings = [
                    "respectsExistingLineBreaks": true, "lineBreakBeforeControlFlowKeywords": false, "lineBreakBeforeEachArgument": true,
                    "lineBreakBeforeEachGenericRequirement": true, "prioritizeKeepingFunctionOutputTogether": true,
                    "indentConditionalCompilationBlocks": true, "indentSwitchCaseLabels": false, "spacesAroundRangeFormationOperators": false,
                ]
                for (name, value) in settings {
                    #expect(try Swift.Bool(json: #require(format[name])) == value, "\(name)")
                }
                let linter = policy.linter(bundle: .product, rules: []).contents
                #expect(linter.hasSuffix("}\n"))
                #expect(linter.filter(\.isNewline).count == 1)
                #expect(linter.contains(#""bundle":"product""#))
            }

            @Test
            func `the linter's environment names the repository it judges`() {
                func environment(_ repository: Rule.Repository.Coordinate?) -> [Swift.String: Swift.String]? {
                    policy.profile(
                        format: (executable: "/f", tool: .init("f"), configuration: "/f.json"),
                        lint: (executable: "/l", tool: .init("l"), configuration: "/l.yml"),
                        linter: (executable: "/r", tool: .init("r"), configuration: "/r.json"),
                        bundle: .product,
                        linterRules: [],
                        repository: repository
                    ).engines.first { $0.id.token == "swift-linter" }?.environment
                }
                let coordinate = Rule.Repository.Coordinate(name: "rule")
                #expect(environment(nil) == ["SWIFT_LINTER_BUNDLE": "product"])
                #expect(environment(coordinate) == ["SWIFT_LINTER_BUNDLE": "product", Rule.Repository.Coordinate.variable: coordinate.description])
            }

            @Test
            func `a root that ends with a slash is the same root`() {
                #expect(policy.reports(warning: "force_try", path: "/work/repo/Tests/File.swift", root: "/work/repo/"))
                #expect(!policy.reports(warning: "force_try", path: "/work/repository/Tests/File.swift", root: "/work/repo"))
            }
        }
    }
#endif
