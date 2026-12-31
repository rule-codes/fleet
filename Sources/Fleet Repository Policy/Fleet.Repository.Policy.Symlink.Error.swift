#if Command
    public import Fleet

    extension Fleet.Repository.Policy.Symlink {
        public enum Error: Swift.Error, Hashable {
            case unreadableRoot(String)
            case unreadablePath(String)
        }
    }
#endif
