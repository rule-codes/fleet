import Fleet
import Fleet_Checkout
import Testing

@Suite struct `Fleet.Checkout.Place Tests` {
    @Test(
        arguments: [
            ("Sources/Shop SQL/Order.swift", "Shop SQL", .source), ("Tests/Shop Tests/A/Order Tests.swift", "Shop Tests", .test),
            ("app/Sources/Shop/Order.swift", "Shop", .source), ("Sources/main.swift", nil, .source), ("Sources", nil, .source), ("Tests/A.swift", nil, .test),
            ("Package.swift", nil, .manifest), ("app/Package@swift-6.4.swift", nil, .manifest), ("ShopTests/Order.swift", nil, .test),
            ("Shop/Order.swift", nil, .source), ("README.md", nil, nil), ("", nil, nil),
        ] as [(Swift.String, Swift.String?, Fleet.Source.Kind?)]
    )
    func `a path gives the target it lies in and the kind of its file`(path: Swift.String, target: Swift.String?, kind: Fleet.Source.Kind?) {
        let place = Fleet.Checkout.Place(.init(path))
        #expect(place.target == target)
        #expect(place.kind == kind)
    }
}
