#if Command && !os(Windows)
    package import Fleet
    import Fleet_Shell

    extension Fleet {
        package struct Guard {
            let shell: Fleet.Shell

            package init(home: Swift.String) { self.shell = Fleet.Shell(home: home, following: .stated) }
        }
    }
#endif
