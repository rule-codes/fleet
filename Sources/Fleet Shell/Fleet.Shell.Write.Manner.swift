#if Command && !os(Windows)
    package import Git
    package import Git_Command
    internal import Fleet

    extension Fleet.Shell.Write {
        package enum Manner: Swift.Hashable {
            case changed
            case placed
            case removed
            case patched
            case restored(from: Git.Revision)
            case forced
            case guessed
        }
    }
#endif
