#if Command
    import Fleet
    import Product_Macro

    extension Fleet.Fork.Surface.Side {
        @Memberwise
        package struct Mode: Swift.Sendable, Swift.Hashable {
            package var nonsending: Swift.Bool
            package var concise: Swift.Bool
        }
    }
#endif
