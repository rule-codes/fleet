#if Command && !os(Windows)
    import Guidance
    import Rule

    extension Rule.Delivery.Hook {
        struct Found {
            var fresh: [Guidance.Fitting] = []
            var age: Swift.Duration?
            var missed: [Swift.String] = []
            var isLate = false
            var short: [Swift.String] = []
            var unjudged: Swift.String?
        }
    }
#endif
