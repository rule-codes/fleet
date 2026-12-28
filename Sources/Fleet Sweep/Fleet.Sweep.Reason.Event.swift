#if Command
    import Fleet

    extension Fleet.Sweep.Reason {
        enum Event { case started, passed, skipped, failed, issue }
    }
#endif
