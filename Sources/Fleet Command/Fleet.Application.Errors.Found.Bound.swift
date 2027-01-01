#if Command
    import Fleet

    extension Fleet.Application.Errors.Found {
        struct Bound {
            let elapsed: () -> Swift.Duration
        }
    }

    extension Fleet.Application.Errors.Found.Bound {
        static let naming = Swift.Duration.seconds(10 * 60)
        static let whole = Swift.Duration.seconds(25 * 60)

        init(started: Swift.ContinuousClock.Instant) {
            self.init { Swift.ContinuousClock.now - started }
        }

        func deadline(failed: Swift.Duration) -> Swift.Duration {
            Swift.min(failed + Self.naming, Self.whole)
        }
    }
#endif
