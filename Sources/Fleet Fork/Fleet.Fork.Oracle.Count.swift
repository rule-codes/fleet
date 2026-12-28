#if Command
    package import Fleet
    package import Fleet_Sweep
    internal import Package

    extension Fleet.Fork.Oracle {
        package struct Count: Swift.Sendable, Swift.Equatable {
            package var upstream: Swift.Int
            package var own: Swift.Int

            init(upstream: Swift.Int = 0, own: Swift.Int = 0) {
                self.upstream = upstream
                self.own = own
            }

            package init(
                reports: [Swift.String],
                ended: [Fleet.Sweep.XUnit.Failure] = [],
                upstream targets: [Swift.String],
                extended: Listing = .init(tests: [])
            ) {
                let suites = extended.suites
                let theirs = Swift.Set(targets.map { Package::Package.Module(of: $0).name }).union(suites)
                self.init()
                for (name, module) in Fleet.Sweep.XUnit(reports: reports, by: { Listing.key(of: Swift.String($0), among: suites) }).modules {
                    if theirs.contains(name) {
                        upstream += module.tests
                    } else {
                        own += module.tests
                    }
                }
                for test in ended {
                    if theirs.contains(Listing.key(of: test.suite, among: suites)) { upstream += 1 } else { own += 1 }
                }
            }
        }
    }
#endif
