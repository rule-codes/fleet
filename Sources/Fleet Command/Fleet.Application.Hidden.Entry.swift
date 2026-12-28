#if Command
    import Fleet

    extension Fleet.Application.Hidden {
        struct Entry {
            let function: Swift.String
            let sources: [Swift.String]
            let lines: [Swift.String]
        }
    }
#endif
