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
        }
    }

    extension Fleet.Application.Allocations.Allowance {
        mutating func stated(target: Swift.String, call: Swift.String, count: Swift.Int, original: Fleet::Fleet.Counted.Original?) -> Swift.Int? {
            let subject = "\(Package::Package.Module(of: target).name).\(call)"
            let naming = lines.filter { $0.subject == subject && $0.holds(on: platform) }
            guard let first = naming.first else { return nil }
            named.formUnion(naming.map(\.number))
            for line in naming.dropFirst() {
                unneeded.append("\(line.place): difference \(first.number) already states the count of `\(subject)`")
            }
            if case .counted(let before) = original, count <= before {
                unneeded.append("\(first.place): `\(subject)` no longer needs it: \(count) allocations, the original \(before)")
            }
            return first.held
        }

        var failures: [Swift.String] {
            lines.filter { $0.fault != nil }.map(\.message)
                + lines.filter { $0.holds(on: platform) && !named.contains($0.number) }.map {
                    "\($0.place): no counted call is named `\($0.subject)`"
                }
                + unneeded
        }
    }
#endif
