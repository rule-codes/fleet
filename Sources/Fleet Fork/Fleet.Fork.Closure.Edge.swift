#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Fork.Closure {
        @Memberwise
        package struct Edge: Swift.Sendable, Swift.Hashable {
            package var upstream: Upstream
            package var need: Need
        }
    }
#endif
