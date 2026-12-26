#if Command && !os(Windows)
    package import Git_Command
    package import Rule

    extension Rule.Shell.Write {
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
