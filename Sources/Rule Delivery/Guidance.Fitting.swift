#if Command && !os(Windows)
    package import Guidance
    import Rule

    extension Guidance.Fitting {
        // swift-linter:disable:next raw concept
        // REASON: the first eight characters of the digest of a text, which is no semantic version
        package var version: Swift.String { Swift.String(Rule.Delivery.digest(text).prefix(8)) }
    }
#endif
