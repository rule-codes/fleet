#if Command
    import Fleet
    import Sweep

    extension Fleet.Sweep.Batch.Trial {
        enum Reading {
            case settled([Dependent])
            case wants(Swift.Int, within: Swift.ClosedRange<Swift.Int>)
        }
    }
#endif
