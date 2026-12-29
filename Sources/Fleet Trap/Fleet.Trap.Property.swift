#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Property {
            let file: File
            let module: Swift.String
            let start: Swift.Int
            let wrappers: [Swift.String]
            let shared: Swift.Bool
        }
    }
#endif
