#if Command
    internal import Fleet

    extension Fleet.Laws.Visitor {
        struct Scope {
            let text: Swift.String
            let path: [Swift.String]
            let references: [Fleet.Laws.Reference]
            let isPublic: Swift.Bool
            let isHidden: Swift.Bool
            let isAnswered: Swift.Bool
        }
    }
#endif
