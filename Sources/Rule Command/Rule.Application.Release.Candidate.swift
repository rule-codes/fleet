#if Command
    import Rule
    import Version

    extension Rule.Application.Release {
        struct Candidate: Swift.Sendable {
            let name: Swift.String
            let version: Version.Semantic
            let takes: Swift.Set<Swift.String>
            let change: Change
        }
    }
#endif
