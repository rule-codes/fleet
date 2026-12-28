#if Command
    internal import Product_Macro
    package import Fleet
    internal import SwiftSyntax

    extension Fleet.Rename.Forwarder {
        @Memberwise
        package struct Key: Sendable, Hashable {
            package let name: Swift.String
            package let target: Swift.String
            package let rewrite: Swift.Bool

            package init(_ site: Fleet.Rename.Site) {
                self.init(name: Fleet.Rename.Name(site.old).last, target: site.new, rewrite: site.rewrite)
            }
        }
    }
#endif
