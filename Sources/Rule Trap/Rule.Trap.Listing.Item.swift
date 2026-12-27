#if Command
    internal import Rule

    extension Rule.Trap.Listing {
        enum Item: Hashable {
            case body(Swift.Int, entered: Swift.Bool)
            case property(Swift.String)
            case shape(Swift.Int)
        }
    }
#endif
