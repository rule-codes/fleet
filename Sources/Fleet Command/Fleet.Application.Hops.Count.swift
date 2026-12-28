#if Command
    import Object_Code
    import Fleet

    extension Fleet.Application.Hops {
        struct Count {
            let functions: Swift.Int
            let switches: Swift.Int
            let spawns: Swift.Int
            let unknown: Swift.Int
            let neither: Swift.Int
        }
    }

    extension Fleet.Application.Hops.Count {
        init(_ verdicts: [`Object Code`.Hop.Verdict]) {
            self.init(
                functions: verdicts.count,
                switches: verdicts.count { if case .switches = $0 { true } else { false } },
                spawns: verdicts.count { if case .spawns = $0 { true } else { false } },
                unknown: verdicts.count { if case .unknown = $0 { true } else { false } },
                neither: verdicts.count { if case .clean = $0 { true } else { false } }
            )
        }
    }
#endif
