#if Command
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Tag {
        struct Reading: Swift.Sendable {
            var snapshot: [Pin]
            var members: [Fleet::Fleet.Composition.Member]
            var takes: [Swift.String: Swift.Set<Swift.String>]
            var reasons: [Swift.String: [Swift.String]]
        }
    }
#endif
