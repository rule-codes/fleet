import Rule
import Testing

@Suite struct `Rule.Repository.Coordinate Tests` {
    @Test func `a repository of rule-codes has a coordinate, and one of another owner has none`() {
        let coordinate = Rule.Repository.Coordinate(.init(owner: "rule-codes", name: "byte"), kind: .atom)
        #expect(coordinate == .init(name: "byte", kind: .atom))
        #expect(coordinate?.description == "rule-codes/byte")
        #expect(Rule.Repository.Coordinate(.init(owner: "coenttb", name: "byte")) == nil)
        #expect(Rule.Repository.Coordinate(.init(owner: "rule-codes", name: "")) == nil)
        #expect(Rule.Repository.Coordinate(.init(owner: "rule-codes", name: "a/b")) == nil)
    }

    @Test func `what is sold or shown is linted as a product, all else as a package`() {
        #expect(["product", "instance", "host", "house", "film"].allSatisfy { Rule.Repository.Coordinate.bundle(kind: $0) == "product" })
        #expect(["atom", ""].allSatisfy { Rule.Repository.Coordinate.bundle(kind: $0) == "rule" })
    }
}
