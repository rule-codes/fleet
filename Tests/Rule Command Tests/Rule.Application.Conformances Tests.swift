#if Command
    import Rule
    import Rule_Conformance
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Conformances {
        @Suite struct Test {
            @Test func `a conformance probe turns on every trait that the package names`() throws {
                let traits = try Rule.Application.Conformances.traits(
                    dumped: #"{"traits":[{"name":"default","enabledTraits":[]},{"name":"Serializer"},{"name":"Coder"}]}"#
                )
                #expect(traits == ["Coder", "Serializer"])
                let manifest = Rule.Application.Conformances.manifest(dependency: "/p/pair", products: ["Pair"], traits: traits)
                #expect(manifest.contains(#".package(path: "/p/pair", traits: ["Coder", "Serializer"]),"#))
                #expect(Rule.Application.Conformances.manifest(dependency: "/p/pair", products: ["Pair"]).contains(#".package(path: "/p/pair"),"#))
            }

            @Test func `a probe that does not resolve is named by its error, ahead of the progress around it`() throws {
                let log = """
                    Fetching https://github.com/rule-codes/apple from cache
                    Computing version for https://github.com/rule-codes/apple
                    error: Dependencies could not be resolved because no versions of 'ietf' match the requirement 0.1.0..<0.2.0.
                    Computed https://github.com/rule-codes/apple at 0.1.0 (0.00s)
                    """
                let said = Rule.Application.Conformances.said(log)
                #expect(said == "error: Dependencies could not be resolved because no versions of 'ietf' match the requirement 0.1.0..<0.2.0.")
                let root = "/home/runner/work/.github/.github/work/reportfleet/apple-darwin"
                let failure = Rule.Conformance.Diagnostic(file: try Rule.Application.Compose.path(root), line: 0, error: true, message: said)
                let line = "rule codes conformances: " + Rule.Application.Conformances.unbuilt([failure], at: root)
                #expect(line.prefix(300).contains("no versions of 'ietf' match the requirement 0.1.0..<0.2.0"))
            }

            @Test func `a compile error of the probe leads with its message, and its file is named from the package`() throws {
                let failure = Rule.Conformance.Diagnostic(file: try Rule.Application.Compose.path("/w/pair/Sources/Pair/A.swift"), line: 3, error: true, message: "cannot find 'x' in scope")
                #expect(
                    Rule.Application.Conformances.unbuilt([failure], at: "/w/pair")
                        == "the package does not build: error: cannot find 'x' in scope (Sources/Pair/A.swift:3)"
                )
            }

            @Test func `output without an error line is told by its last lines`() {
                #expect(Rule.Application.Conformances.said("one\ntwo\nthree\nfour\nfive\nsix\n") == "two three four five six")
            }
        }
    }
#endif
