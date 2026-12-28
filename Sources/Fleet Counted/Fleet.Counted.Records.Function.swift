#if Command
    internal import Fleet

    extension Fleet.Counted.Records {
        struct Function {
            let name: Swift.String
            let parameters: [(label: Swift.String?, name: Swift.String)]
        }
    }
#endif
