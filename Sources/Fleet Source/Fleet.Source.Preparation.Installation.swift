#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Source.Preparation {
        @Memberwise
        package struct Installation: Sendable {
            package let executable: Swift.String
            package let tool: Tool
        }
    }
#endif
