#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Limits {
        @Memberwise
        package struct Test: Hashable, Sendable {
            package let id: Swift.String
            package let name: Swift.String
            package let place: Place?
        }
    }

    extension Fleet.Limits.Test {
        package var filter: Swift.String {
            "^" + id.map { #"\^$.|?*+()[]{}/"#.contains($0) ? "\\\($0)" : "\($0)" }.joined() + "$"
        }
    }
#endif
