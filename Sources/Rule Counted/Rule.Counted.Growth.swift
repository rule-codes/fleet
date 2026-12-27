#if Command
    internal import Rule

    extension Rule.Counted {
        package enum Growth {
        }
    }

    extension Rule.Counted.Growth {
        package static let size = 1024

        package static let sizes = [size, 2 * size, 4 * size]
    }
#endif
