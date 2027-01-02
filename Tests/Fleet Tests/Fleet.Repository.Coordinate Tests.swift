import Fleet
import Fleet_Test_Support
import Testing

@Suite(.instance) struct `Fleet.Repository.Coordinate Tests` {
    @Test func `a repository of rule-codes has a coordinate, and one of another owner has none`() {
        let coordinate = Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "byte"), in: "rule-codes", kind: .atom)
        #expect(coordinate == .init(name: "byte", kind: .atom))
        #expect(coordinate?.slug(in: "rule-codes").description == "rule-codes/byte")
        #expect(Fleet.Repository.Coordinate(.init(owner: "coenttb", name: "byte"), in: "rule-codes") == nil)
        #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: ""), in: "rule-codes") == nil)
        #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "a/b"), in: "rule-codes") == nil)
    }

    @Test func `what is sold or shown is linted as a product, all else as a package`() {
        #expect(["product", "instance", "host", "house", "film"].allSatisfy { Fleet.Repository.Coordinate.bundle(kind: $0) == "product" })
        #expect(["atom", ""].allSatisfy { Fleet.Repository.Coordinate.bundle(kind: $0) == "rule" })
    }
}
