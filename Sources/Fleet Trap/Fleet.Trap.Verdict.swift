#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Verdict {
            var safe: Swift.Bool
            var ways: [Swift.Set<Swift.String>] = []
            var causes: [Site] = []
        }
    }

    extension Fleet.Trap.Verdict {
        mutating func take(_ more: [Fleet.Trap.Site]) {
            for cause in more where causes.count < Fleet.Trap.Listing.most && !causes.contains(cause) { causes.append(cause) }
        }
    }
#endif
