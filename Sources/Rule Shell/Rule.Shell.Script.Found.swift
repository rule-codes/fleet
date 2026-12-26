#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script {
        struct Found {
            var paths: [Swift.String] = []
            var isOpen = false
            var guesses: [Swift.String] = []
            var folders: [Swift.String] = []
        }
    }
#endif
