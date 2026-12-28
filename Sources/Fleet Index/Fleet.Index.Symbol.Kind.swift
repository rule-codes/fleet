#if Command
    internal import Fleet

    extension Fleet.Index.Symbol {
        package enum Kind: Hashable, Sendable {
            case interface
            case function
            case other
        }
    }

    extension Fleet.Index.Symbol.Kind {
        package init(code: Swift.UInt64) {
            switch code {
            case 8: self = .interface
            case 12, 18: self = .function
            default: self = .other
            }
        }
    }
#endif
