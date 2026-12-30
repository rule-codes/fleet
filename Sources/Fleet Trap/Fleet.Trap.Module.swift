#if Command
    package import Path
    package import Fleet
    import Product_Macro

    extension Fleet.Trap {
        @Memberwise
        package struct Module {
            package let name: Swift.String
            package let package: Swift.String
            package let own: Swift.Bool
            package let files: [(path: Path::Path, tree: Node, text: Swift.String)]
            @Default([]) package let shims: Swift.Set<Swift.String>
        }
    }
#endif
