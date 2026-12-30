#if Command && !os(Windows)
    public import Git
    public import Git_Command
    public import Fleet

    extension Fleet.Shell.Write {
        public enum Manner: Swift.Hashable {
            case changed
            case placed
            case removed
            case patched
            case restored(from: Git.Revision)
            case forced
            case guessed
        }
    }

    extension Fleet.Shell.Write.Manner: Swift.Sendable {}
#endif
