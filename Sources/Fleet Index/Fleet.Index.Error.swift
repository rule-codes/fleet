#if Command
    internal import Fleet

    extension Fleet.Index {
        package enum Error: Swift.Error, Hashable, Sendable {
            case signature
            case compressed
            case version(Swift.UInt64)
            case malformed
        }
    }
#endif
