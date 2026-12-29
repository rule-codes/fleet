#if Command
    import SwiftParser
    import SwiftSyntax
    import Testing

    @testable import Fleet_Manifest

    extension ManifestDefaultTraitVisitor {
        @Suite struct Test {
            static let sources: [(source: Swift::String, traits: Swift::Set<Swift::String>?)] = [
                ("[.default(enabledTraits: [\"A\", \"B\"])]", ["A", "B"]),
                ("[.default(enabledTraits: [])]", []),
                ("[.default(enabledTraits: [\"A\", name])]", nil),
                ("[.default(enabledTraits: all)]", nil),
                ("[.default(name: \"A\")]", nil),
                ("[.trait(name: \"A\", enabledTraits: [\"B\"])]", nil),
                ("[default(enabledTraits: [\"A\"])]", nil),
                ("[.default(enabledTraits: [\"A\"]), .default(enabledTraits: [\"B\"])]", nil),
                ("[]", nil),
            ]

            @Test(arguments: sources)
            func `the default traits of a manifest are those its one statement lists`(source: Swift::String, traits: Swift::Set<Swift::String>?) {
                #expect(Manifest.defaults(in: source) == traits)
            }

            @Test func `a statement of default traits stands where its call begins`() {
                let visitor = ManifestDefaultTraitVisitor(tree: Parser.parse(source: "[ .default(enabledTraits: [])]"))
                #expect(visitor.defaults.map(\.position.utf8Offset) == [2])
            }
        }
    }
#endif
