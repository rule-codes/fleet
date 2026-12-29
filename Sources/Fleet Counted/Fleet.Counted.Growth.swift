#if Command
    internal import Fleet

    extension Fleet.Counted {
        package enum Growth {
        }
    }

    extension Fleet.Counted.Growth {
        package static let size = 1024

        package static let sizes = [size, size << 1, size << 2]
    }
#endif
