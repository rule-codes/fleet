#if Command
    import Fleet

    extension Fleet.Application.Fork.Baselines {
        package struct Row: Sendable, Swift.Equatable {
            package var name: Swift.String
            package var baseline: Swift.String

            package init(name: Swift.String, baseline: Swift.String) {
                self.name = name
                self.baseline = baseline
            }
        }
    }
#endif
