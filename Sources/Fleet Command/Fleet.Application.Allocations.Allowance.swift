#if Command
    import Fleet
    import Fleet_Counted
    import Fleet_Fork
    import Package

    extension Fleet.Application.Allocations {
        struct Allowance {
            private let lines: [Fleet::Fleet.Fork.Difference]
            private let platform: Fleet::Fleet.Fork.Difference.Platform
            private var named: Swift.Set<Swift.Int> = []
            private var unneeded: [Swift.String] = []

            init(_ accepted: Fleet::Fleet.Fork.Accepted, on platform: Fleet::Fleet.Fork.Difference.Platform = .current) {
                self.lines = accepted.differences.filter { $0.kind == .allocates }
                self.platform = platform
            }

            init(of folder: Swift.String, isFork: Swift.Bool, on platform: Fleet::Fleet.Fork.Difference.Platform = .current) {
                self.init(isFork ? Fleet.Application.Fork.accepted(of: folder) : .init(), on: platform)
            }
        }
    }

    extension Fleet.Application.Allocations.Allowance {
        mutating func stated(target: Swift.String, call: Swift.String, count: Swift.Int, original: Fleet::Fleet.Counted.Original?) -> Swift.Int? {
            let subject = "\(Package::Package.Module(of: target).name).\(call)"
            let naming = lines.filter { $0.subject == subject && $0.holds(on: platform) }
            guard let first = naming.first else { return nil }
            named.formUnion(naming.map(\.line))
            for line in naming.dropFirst() {
                unneeded.append("README line \(line.line): line \(first.line) already states the count of `\(subject)`")
            }
            if case .counted(let before) = original, count <= before {
                unneeded.append("README line \(first.line): `\(subject)` no longer needs it: \(count) allocations, the original \(before)")
            }
            return first.held
        }

        var failures: [Swift.String] {
            lines.filter { $0.fault != nil }.map(\.message)
                + lines.filter { $0.holds(on: platform) && !named.contains($0.line) }.map {
                    "README line \($0.line): no counted call is named `\($0.subject)`"
                }
                + unneeded
        }
    }
#endif
