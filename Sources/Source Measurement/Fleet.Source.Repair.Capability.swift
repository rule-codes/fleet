#if Command
    extension Fleet.Source.Repair {
        package enum Capability: Hashable, Sendable {
            case automatic
            case guarded
            case transactional
            case unavailable(Fleet::Fleet.Source.Reason)
        }
    }
#endif
