#if Command && !os(Windows)
    package import Guidance
    import Rule

    extension Guidance.Fitting {
        package var version: Swift.String { Swift.String(Rule.Delivery.digest(text).prefix(8)) }
    }
#endif
