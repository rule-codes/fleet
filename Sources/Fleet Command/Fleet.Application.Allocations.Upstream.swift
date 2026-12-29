#if Command
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        enum Upstream {
            case unavailable(Fleet::Fleet.Counted.Baseline)
            case fetched(Original)
        }
    }
#endif
