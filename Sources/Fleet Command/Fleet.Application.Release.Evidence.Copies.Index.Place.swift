#if Command
    import Fleet
    import JSON

    extension Fleet.Application.Release.Evidence.Copies.Index {
        struct Place: Swift.Sendable {
            let source: (index: Swift.Int, name: Swift.String)
            let file: (index: Swift.Int, path: Swift.String)
            let at: Swift.Int
            let line: Swift.Int
        }
    }
#endif
