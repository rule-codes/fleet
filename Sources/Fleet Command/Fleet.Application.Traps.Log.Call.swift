#if Command
    import Fleet

    extension Fleet.Application.Traps.Log {

        struct Call {
            let target: Target?
            let line: Swift.String
            let invocation: Fleet.Application.Traps.Invocation
        }
    }
#endif
