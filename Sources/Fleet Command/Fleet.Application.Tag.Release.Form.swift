#if Command
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Tag.Release {
        struct Form: Swift.Sendable {
            let taken: [Fleet::Fleet.Composition.Taken]
            let reasons: [Swift.String]
        }
    }
#endif
