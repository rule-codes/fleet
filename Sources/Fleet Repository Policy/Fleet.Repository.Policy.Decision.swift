#if Command
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Decision: Hashable, Sendable {
            case excluded(Exclusion)
            case converged
            case enable
        }
    }
#endif
