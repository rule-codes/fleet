#if Command
    internal import Rule

    extension Rule.Counted.Records {
        struct Function {
            let name: Swift.String
            let parameters: [(label: Swift.String?, name: Swift.String)]
        }
    }
#endif
