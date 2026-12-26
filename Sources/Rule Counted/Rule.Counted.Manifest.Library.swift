#if Command
    package import Git
    package import Package
    internal import Rule

    extension Rule.Counted.Manifest {
        package struct Library: Sendable, Hashable {
            package let product: Package::Package.Product.Name
            package let target: Swift.String
            package let path: Git.Path
            package let settings: [Swift.String]
            package let dynamic: Swift.Bool

            package init(product: Package::Package.Product.Name, target: Swift.String, path: Git.Path, settings: [Swift.String] = [], dynamic: Swift.Bool = false) {
                self.product = product
                self.target = target
                self.path = path
                self.settings = settings
                self.dynamic = dynamic
            }
        }
    }
#endif
