#if Command
    import Fleet
    import Product_Macro
    package import Sweep

    extension Fleet.Sweep.Batch {
        @Memberwise
        package struct Verdict: Swift.Sendable {
            package let comparisons: [Sweep::Sweep.Comparison]
            package let next: Sweep::Sweep.List?
            package let platforms: [Swift.String]
        }
    }
#endif
