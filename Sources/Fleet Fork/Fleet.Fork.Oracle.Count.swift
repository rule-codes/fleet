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
                let modules = Fleet.Sweep.XUnit(reports: reports, by: { Listing.key(of: Swift.String($0), among: suites) }).modules
                func count(_ isCounted: (Swift.String) -> Swift.Bool) -> Swift.Int {
                    let ends = ended.count { isCounted(Listing.key(of: $0.suite, among: suites)) }
                    return modules.filter { isCounted($0.key) }.reduce(ends) { $0 &+ $1.value.tests }
                }
                self.init(upstream: count(theirs.contains), own: count { !theirs.contains($0) })
            }
        }
    }
#endif
