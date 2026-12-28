#if Command
    import Fleet
    import Version

    extension Fleet.Application.Release {
        struct Candidate: Swift.Sendable {
            let name: Swift.String
            let version: Version.Semantic
            let takes: Swift.Set<Swift.String>
            let change: Change
        }
    }
#endif
