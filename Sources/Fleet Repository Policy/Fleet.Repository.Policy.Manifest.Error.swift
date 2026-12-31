#if Command
    public import Fleet

    extension Fleet.Repository.Policy.Manifest {
        public enum Error: Swift.Error, Hashable {
            case unreadableRoot(String)
        }
    }
#endif
