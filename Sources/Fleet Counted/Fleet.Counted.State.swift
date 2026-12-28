#if Command
    internal import Fleet

    extension Fleet.Counted {
        package enum State: Swift.String, Sendable, Hashable {
            case green
            case red
            case empty
        }
    }

    extension Fleet.Counted.State {
        package init(counted: Swift.Int, over: Swift.Int, uncounted: Swift.Int) {
            self =
                if over > 0 || uncounted > 0 {
                    .red
                } else if counted > 0 {
                    .green
                } else {
                    .empty
                }
        }
    }

    extension Fleet.Counted.State: Swift.CustomStringConvertible {
        package var description: Swift.String { rawValue }
    }
#endif
