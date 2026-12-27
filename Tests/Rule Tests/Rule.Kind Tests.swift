import Rule
import Testing

@Suite struct `Rule.Kind Tests` {
    @Test func `each class is read back from its name`() {
        #expect(Rule.Kind.allCases.map(\.name) == ["atom", "standard", "composition", "extensions", "control"])
        #expect(Rule.Kind.allCases.allSatisfy { Rule.Kind(name: $0.name) == $0 })
        #expect(Rule.Kind(name: "product") == nil)
    }

    @Test func `census computes an atom and a composition, and every class but control is a library`() {
        #expect(["atom", "composition"].allSatisfy(Rule.Kind.computes))
        #expect(!Rule.Kind.computes("standard"))
        #expect(!Rule.Kind.computes(nil))
        #expect(["atom", "standard", "composition", "extensions", "pre-institute"].allSatisfy(Rule.Kind.library))
        #expect(!["control", "product"].contains(where: Rule.Kind.library))
    }
}
