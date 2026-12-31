#if Command
    package import Fleet

    extension Fleet {
        package enum Rename {}
    }

    extension Fleet.Rename {
        package static let marker = "rewrite: "
    }
#endif
