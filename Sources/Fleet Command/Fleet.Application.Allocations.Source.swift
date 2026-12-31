#if Command
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite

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
            var read: [Swift.String] = []
            var edited: Swift.String? = nil
        }
    }

    extension Fleet.Application.Allocations.Source {
        var folder: Swift.String { checkout ?? "." }

        var built: Swift.String? { checkout ?? edited }

        var identity: Swift.String { location.map(Benchmark.Suite.Package.identity(of:)) ?? package }
    }
#endif
