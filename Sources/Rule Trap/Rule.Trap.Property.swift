#if Command
    internal import Rule

    extension Rule.Trap {
        struct Property {
            let file: File
            let module: Swift.String
            let start: Swift.Int
            let wrappers: [Swift.String]
        }
    }
#endif
