#if Command
    import Fleet
    import Fleet_Sweep
    import Version

    extension Fleet.Application.Release {
        struct Listed: Swift.Sendable {
            let tags: [Swift.String: Fleet::Fleet.Sweep.Tag]
            let versions: [Swift.String: Version.Semantic]
        }
    }
#endif
