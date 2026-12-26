#if Command
    public import Rule

    extension Rule.Repository.Policy {
        public enum Decision: Hashable, Sendable {
            case excluded(Exclusion)
            case converged
            case enable
        }
    }
#endif
