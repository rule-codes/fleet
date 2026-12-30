#if Command
    package import Fleet
    package import Fleet_Sweep

    extension Fleet.Fork.Oracle {
        package struct Apart: Swift.Sendable, Swift.Equatable {
            package private(set) var ended: [Fleet.Sweep.XUnit.Failure] = []
            package private(set) var reports: [Swift.String] = []
            let missing: Listing
            var pending: [Listing]
            var runs: Swift.Int

            package init(missing: Listing, runs: Swift.Int = 200) {
                self.missing = missing
                self.pending = missing.tests.isEmpty ? [] : [missing]
                self.runs = runs
            }
        }
    }

    extension Fleet.Fork.Oracle.Apart {
        package var next: Fleet.Fork.Oracle.Listing? {
            runs > 0 ? pending.last : nil
        }

        package func ends(_ test: Swift.String) -> Swift.Bool {
            !Fleet.Fork.Oracle.Listing(tests: [test]).failed(ended).tests.isEmpty
        }

        package mutating func take(reports found: [Swift.String], trap: Swift.String?) {
            guard let part = next else { return }
            _ = pending.popLast()
            runs -= 1
            reports += found
            let lost = part.missing(in: found)
            guard let trap else { return }
            if part.tests.count == 1 {
                ended += lost.failures(message: "it ends the process of the tests: \(trap)")
            } else {
                pending += lost.halves.reversed()
            }
        }

        package func gaps(trap: Swift.String) -> [Fleet.Fork.Oracle.Gap] {
            let left = pending.flatMap(\.tests)
            if !left.isEmpty {
                let named = left.prefix(10).joined(separator: ", ")
                return [.init(kind: .run, message: "\(left.count) tests gave no result: \(named)\(left.count > 10 ? ", …" : "")")]
            }
            guard ended.isEmpty, missing.missing(in: reports) != missing else { return [] }
            return [.init(kind: .run, message: "the run lost tests that end well when they run apart: \(trap)")]
        }
    }
#endif
