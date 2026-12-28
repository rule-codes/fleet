#if Command
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Source.Surface {
        @Memberwise
        struct Scope {
            let name: Swift.String
            let visible: Swift.Bool
            let exported: Swift.Bool
        }
    }

    extension Fleet.Source.Surface.Scope {
        static var file: Self { .init(name: "", visible: true, exported: false) }
    }
#endif
