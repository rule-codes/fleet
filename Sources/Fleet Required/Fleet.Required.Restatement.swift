#if Command
    internal import Fleet

    extension Fleet.Required {
        package enum Restatement: Hashable, Sendable {
            case declaration
            case choice
        }
    }
#endif
