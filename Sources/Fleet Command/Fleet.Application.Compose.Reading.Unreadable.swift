#if Command
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Compose.Reading {
        struct Unreadable {
            var member: Fleet::Fleet.Composition.Member
            var detail: Swift.String
        }
    }
#endif
