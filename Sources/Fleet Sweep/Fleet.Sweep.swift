#if Command
    package import Fleet

    extension Fleet {
        package enum Sweep {}
    }

    extension Fleet.Sweep {
        package static let defaults = "linux-default"

        package static let fetch = "fetch"
    }
#endif
