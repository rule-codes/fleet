#if Command
    internal import Fleet
    internal import Path

    extension Fleet.Trap {
        struct Property {
            let file: File
            let module: Swift.String
            let start: Swift.Int
            let wrappers: [Swift.String]
            let shared: Swift.Bool
        }
    }

    extension Fleet.Trap.Property {
        static var none: Self { .init(file: .init(package: "", path: "none"), module: "", start: -1, wrappers: [], shared: false) }
    }
#endif
