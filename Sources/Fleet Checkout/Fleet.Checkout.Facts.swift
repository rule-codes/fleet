internal import Fleet

extension Fleet.Checkout {
    struct Facts {
        private var own: [Swift.String: Swift.Set<Swift.String>] = [:]
        private var reach: [Swift.String: Swift.Set<Swift.String>] = [:]
        private var tested: [Swift.String: Swift.String] = [:]
        private var names: Swift.Set<Swift.String> = []
    }
}

extension Fleet.Checkout.Facts {
    var targets: [Fleet.Checkout.Target] {
        names.map { .init(name: $0, own: own[$0] ?? [], reach: reach[$0] ?? [], tested: tested[$0]) }
    }

    mutating func read(_ name: Swift.String) {
        names.insert(name)
    }

    mutating func add(_ fact: Fleet.Checkout.Query.Fact, _ value: Swift.String, to name: Swift.String) {
        names.insert(name)
        if fact == .tested {
            tested[name] = value
        } else if fact == .own {
            own[name, default: []].insert(value)
        } else {
            reach[name, default: []].insert(value)
        }
    }
}
