import Fleet
import Testing

@Suite struct `Fleet.Kind Tests` {
    @Test func `each class is read back from its name`() {
        #expect(Fleet.Kind.allCases.map(\.name) == ["atom", "standard", "composition", "extensions", "control"])
        #expect(Fleet.Kind.allCases.allSatisfy { Fleet.Kind(name: $0.name) == $0 })
        #expect(Fleet.Kind(name: "product") == nil)
    }

    @Test func `census computes an atom and a composition, and every class but control is a library`() {
        #expect(["atom", "composition"].allSatisfy(Fleet.Kind.computes))
        #expect(!Fleet.Kind.computes("standard"))
        #expect(!Fleet.Kind.computes(nil))
        #expect(["atom", "standard", "composition", "extensions", "pre-institute"].allSatisfy(Fleet.Kind.library))
        #expect(!["control", "product"].contains(where: Fleet.Kind.library))
    }
}
