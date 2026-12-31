#if Command
    internal import Source_Swift
    internal import Source
    internal import Fleet

    extension Fleet.Counted.Suite {
        package enum Marker {}
    }

    extension Fleet.Counted.Suite.Marker {
        package static let counted = "counted"
        package static let grown = "grown"
        package static let growing = Source::Source.Swift.Plan.Growth.marker
        package static let timedOut = "timedout"
        package static let stuck = "stuck"
    }
#endif
