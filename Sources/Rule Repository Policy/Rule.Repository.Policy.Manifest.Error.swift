#if Command
    public import Rule

    extension Rule.Repository.Policy.Manifest {
        public enum Error: Swift.Error, Sendable, Hashable {
            case unreadableRoot(String)
        }
    }
#endif
