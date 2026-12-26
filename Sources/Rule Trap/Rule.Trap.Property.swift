#if Command
    internal import Rule

    extension Rule.Trap {
        struct Property {
            let file: File
            let start: Swift.Int
            let fixed: Swift.Bool
        }
    }
#endif
