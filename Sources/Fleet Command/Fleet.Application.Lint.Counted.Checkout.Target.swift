#if Command
    import Fleet

    extension Fleet.Application.Lint.Counted.Checkout {
        struct Target: Sendable {
            let name: Swift.String
            let settings: [Swift.String]
            let files: [Swift.String]
            let uses: [(target: Swift.String, module: Swift.String, folder: Swift.String)]
        }
    }
#endif
