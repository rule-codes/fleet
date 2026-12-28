#if Command
    internal import Fleet

    extension Fleet.Break {
        enum Piece: Sendable, Hashable {
            case text(Swift.String)
            case number
            case source(Swift.Range<Swift.Int>)
        }
    }
#endif
