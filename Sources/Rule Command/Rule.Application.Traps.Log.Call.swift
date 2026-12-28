#if Command
    import Rule

    extension Rule.Application.Traps.Log {

        struct Call {
            let target: Target?
            let line: Swift.String
            let invocation: Rule.Application.Traps.Invocation
        }
    }
#endif
