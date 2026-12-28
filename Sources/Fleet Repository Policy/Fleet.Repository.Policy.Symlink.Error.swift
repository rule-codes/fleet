#if Command
    public import Fleet

    extension Fleet.Repository.Policy.Symlink {
        public enum Error: Swift.Error, Sendable, Hashable {
            case unreadableRoot(String)
            case unreadablePath(String)
        }
    }
#endif
