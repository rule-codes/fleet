#if Command
    internal import Fleet

    extension Fleet.Counted.Suite {
        package enum Marker {}
    }

    extension Fleet.Counted.Suite.Marker {
        package static let counted = "counted"
        package static let grown = "grown"
        package static let growing = "grows with its input"
        package static let timedOut = "timedout"
        package static let stuck = "stuck"
    }
#endif
