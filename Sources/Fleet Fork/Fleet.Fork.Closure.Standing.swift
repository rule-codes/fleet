#if Command
    internal import Fleet

    extension Fleet.Fork.Closure {
        package enum Standing: Swift.Sendable, Swift.Hashable {
            case forked(Swift.String)
            case wanted
            case unread
            case ruled(out: Swift.String)
            case replaced(Swift.String)
            case removed
            case original
            case kept(Swift.String)
        }
    }
#endif
