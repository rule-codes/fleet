#if Command
    internal import Fleet_Counted
    internal import Source
    internal import Source_Swift
    internal import Fleet
    internal import Sweep

    extension Fleet.Sweep.Checks {
        struct Causes {
            var hand: [Swift.String] = []
            var failures: [Swift.String] = []
            var written = 0
            var recorded = 0
            var uncounted = 0

            init(_ lines: [Sweep::Sweep.Allocations.Line]) {
                for case .uncounted(let line) in lines where line.reason != Source::Source.Swift.Plan.Refusal.same {
                    guard line.recorded == nil else {
                        recorded += 1
                        continue
                    }
                    uncounted += 1
                    let cause = Source::Source.Swift.Plan.Refusal.Cause(rawValue: line.cause) ?? .init(reason: line.reason)
                    switch cause {
                    case .hand: hand.append(line.declaration)
                    case .tool: failures.append(line.reason)
                    case .written: written += 1
                    }
                }
            }
        }
    }

    extension Fleet.Sweep.Checks.Causes {
        var failed: Swift.Int { failures.count }

        var text: Swift.String {
            Swift.Dictionary(grouping: failures) { $0 }.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.count)" }.joined(separator: ", ")
        }
    }
#endif
