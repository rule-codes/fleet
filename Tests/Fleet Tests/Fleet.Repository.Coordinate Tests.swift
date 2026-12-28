import Fleet
import Testing

@Suite struct `Fleet.Repository.Coordinate Tests` {
    @Test func `a repository of rule-codes has a coordinate, and one of another owner has none`() {
        let coordinate = Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "byte"), kind: .atom)
        #expect(coordinate == .init(name: "byte", kind: .atom))
        #expect(coordinate?.description == "rule-codes/byte")
        #expect(Fleet.Repository.Coordinate(.init(owner: "coenttb", name: "byte")) == nil)
        #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "")) == nil)
        #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "a/b")) == nil)
    }

    @Test func `what is sold or shown is linted as a product, all else as a package`() {
        #expect(["product", "instance", "host", "house", "film"].allSatisfy { Fleet.Repository.Coordinate.bundle(kind: $0) == "product" })
        #expect(["atom", ""].allSatisfy { Fleet.Repository.Coordinate.bundle(kind: $0) == "rule" })
    }
}
