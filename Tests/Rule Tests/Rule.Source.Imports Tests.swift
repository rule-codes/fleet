#if Command
    import Rule
    import Testing

    @testable import Rule_Source

    extension Rule.Source.Imports {
        @Suite struct Test {
            static let nested =
                "#if Loader\n#if canImport(Darwin)\nimport Path\n#elseif os(Linux)\nimport Path\n#else\nimport Path\n#endif\n#endif\n"

            private func lost(_ before: Swift.String, _ after: Swift.String) -> Swift.Bool {
                Rule.Source.Imports.lost(from: Swift.Array(before.utf8), to: Swift.Array(after.utf8))
            }

            @Test func `an import in each branch of a condition repeats none`() {
                let imports = Rule.Source.Imports(Self.nested)
                for line in [3, 5, 7] { #expect(!imports.repeats(line: line)) }
            }

            @Test func `an import twice under the same conditions, or under fewer of them, is repeated`() {
                #expect(Rule.Source.Imports("import A\nimport A\n").repeats(line: 2))
                #expect(Rule.Source.Imports("import A\n#if B\nimport A\n#endif\n").repeats(line: 3))
                #expect(Rule.Source.Imports("#if B\nimport A\n#endif\nimport A\n").repeats(line: 4))
                #expect(Rule.Source.Imports("import A\nimport A.B\n").repeats(line: 2))
                #expect(!Rule.Source.Imports("#if B\nimport A\n#endif\n#if C\nimport A\n#endif\n").repeats(line: 5))
                #expect(!Rule.Source.Imports("import A\nimport B\n").repeats(line: 2))
            }

            @Test func `an import is lost when no other stands in for it under the same conditions`() {
                #expect(lost(Self.nested, Self.nested.replacing("os(Linux)\nimport Path", with: "os(Linux)")))
                #expect(lost("#if B\nimport A\n#endif\nimport A\n", "#if B\nimport A\n#endif\n"))
                #expect(lost("import A\npublic import A\n", "import A\n"))
                #expect(!lost("import A\npublic import A\n", "public import A\n"))
                #expect(!lost("import A\nimport A\n", "import A\n"))
                #expect(!lost("import A\n#if B\nimport A\n#endif\n", "import A\n#if B\n#endif\n"))
            }
        }
    }
#endif
