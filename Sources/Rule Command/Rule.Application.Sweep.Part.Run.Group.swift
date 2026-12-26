#if Command
    import Rule

    extension Rule.Application.Sweep.Part.Run {
        struct Group {
            let entries: [(name: Swift.String, modules: [Swift.String])]
            let product: Swift.String?
            let listed: [Swift.String]
        }
    }
#endif
