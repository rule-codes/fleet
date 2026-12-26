#if Command
    import Rule
    import Rule_Composition

    extension Rule.Application.Tag.Release {
        struct Form: Swift.Sendable {
            let taken: [Rule::Rule.Composition.Taken]
            let reasons: [Swift.String]
        }
    }
#endif
