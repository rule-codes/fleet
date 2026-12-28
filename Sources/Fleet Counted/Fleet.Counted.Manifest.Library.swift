#if Command
    package import Git
    package import Package
    internal import Fleet
    import Product_Macro

    extension Fleet.Counted.Manifest {
        @Memberwise
        package struct Library: Sendable, Hashable {
            package let product: Package::Package.Product.Name
            package let target: Swift.String
            package let path: Git.Path
            @Default([])
            package let settings: [Swift.String]
            @Default(false)
            package let dynamic: Swift.Bool
        }
    }
#endif
