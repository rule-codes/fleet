#if Command
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        struct Source: Sendable, Hashable {
            let package: Swift.String
            let traits: [Swift.String]
            let support: [Swift.String]
            var locations: [Swift.String: Swift.String] = [:]
            let checkout: Swift.String?
            var location: Swift.String?
            var hand: Swift.String? = nil
            var unread: [Swift.String] = []
        }
    }

    extension Fleet.Application.Allocations.Source {
        var folder: Swift.String { checkout ?? "." }

        var identity: Swift.String { location.map(Fleet::Fleet.Counted.Scratch.identity(of:)) ?? package }
    }
#endif
