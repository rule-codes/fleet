#if Command
    internal import Fleet

    extension Fleet.Sweep.XUnit {
        package struct Module: Swift.Sendable, Swift.Equatable {
            package var tests: Swift.Int
            package var failed: Swift.Int
            package var skipped: Swift.Int
            package var longest: Swift.Int

            package init(tests: Swift.Int = 0, failed: Swift.Int = 0, skipped: Swift.Int = 0, longest: Swift.Int = 0) {
                self.tests = tests
                self.failed = failed
                self.skipped = skipped
                self.longest = longest
            }
        }
    }

    extension Fleet.Sweep.XUnit.Module {
        mutating func add(_ number: Swift.WritableKeyPath<Self, Swift.Int>) {
            self[keyPath: number] = Fleet.Sweep.sum([self[keyPath: number], 1])
        }
    }
#endif
