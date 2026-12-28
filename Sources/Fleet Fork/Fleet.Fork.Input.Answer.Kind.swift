#if Command
    internal import Fleet

    extension Fleet.Fork.Input.Answer {
        package enum Kind: Swift.String, Swift.Sendable, Swift.Hashable {
            case gives
            case refuses
            case ends
        }
    }
#endif
