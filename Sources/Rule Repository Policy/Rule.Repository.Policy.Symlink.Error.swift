#if Command
    public import Rule

    extension Rule.Repository.Policy.Symlink {
        public enum Error: Swift.Error, Sendable, Hashable {
            case unreadableRoot(String)
            case unreadablePath(String)
        }
    }
#endif
