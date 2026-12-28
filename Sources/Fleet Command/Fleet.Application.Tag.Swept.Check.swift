#if Command
    import Fleet

    extension Fleet.Application.Tag.Swept {
        struct Check: Swift.Sendable, Swift.Equatable {
            var head: Swift.String
            var state: Swift.String
            var detail: Swift.String
        }
    }

    extension Fleet.Application.Tag.Swept.Check {
        var passed: Swift.Bool { ["green", "excepted", "empty", "offplatform"].contains(state) }
    }
#endif
