#if Command
    extension Fleet.Source.Repair.Evidence {
        package enum Disposition: Hashable, Sendable {
            case unchanged
            case edits([Edit])
            case refused(Fleet::Fleet.Source.Reason)
        }
    }
#endif
