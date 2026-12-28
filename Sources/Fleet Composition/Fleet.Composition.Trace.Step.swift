#if Command
    import Fleet

    extension Fleet.Composition.Trace {
        package struct Step: Hashable, Sendable {
            package let name: Swift.String
            package let start: Swift.Int
            package let duration: Swift.Int

            package init(name: Swift.String, start: Swift.Int, duration: Swift.Int) {
                self.name = name
                self.start = start
                self.duration = duration
            }
        }
    }
#endif
