#if Command
    internal import Fleet

    extension Fleet.Fork.Closure.Surface {
        enum Access: Swift.Int {
            case hidden
            case plain
            case open
            case exported
        }
    }
#endif
