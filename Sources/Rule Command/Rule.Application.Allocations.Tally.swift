#if Command
    import Git
    import Rule
    import Rule_Counted

    extension Rule.Application.Allocations {
        struct Tally: Sendable {
            var counted = 0
            var over = 0
            var hand = 0
            var failed: [Swift.String: Swift.Int] = [:]
            var absent = 0
            var written = 0
            var recorded = 0
            var unwritten: [Swift.String] = []
            var compared = 0
            var lacking = 0
            var incomparable = 0
        }
    }

    extension Rule.Application.Allocations.Tally {
        var toolFailed: Swift.Int { failed.values.reduce(0, +) }

        var uncounted: Swift.Int { hand + toolFailed + written }

        mutating func take(uncounted reason: Swift.String, recorded isRecorded: Swift.Bool) {
            guard !isRecorded else {
                recorded += 1
                return
            }
            switch Rule::Rule.Counted.Refusal.Cause(reason: reason) {
            case .hand: hand += 1
            case .written: written += 1
            case .tool: failed[reason, default: 0] += 1
            }
        }

        mutating func take(_ original: Rule::Rule.Counted.Original?) {
            switch original {
            case .counted: compared += 1
            case .lacks: lacking += 1
            case .uncounted: incomparable += 1
            case nil: break
            }
        }

        func comparison(_ baseline: Rule::Rule.Counted.Baseline) -> Swift.String {
            let at = baseline.commit.map { " at \($0.description.prefix(12))" } ?? ""
            let why = baseline.unavailable.map { ": \($0)" } ?? ""
            return "a fork: \(compared) calls compared with the original\(at), \(lacking) it lacks and \(incomparable) not counted in it held to zero rule\(why)"
        }

        func verdict(_ settled: Rule.Application.Allocations.Settled) -> Swift.String {
            switch settled {
            case .failed: "notrun"
            case .stopped: "red"
            case .notbuilt: "notbuilt"
            case .ran: unwritten.isEmpty ? "\(Rule::Rule.Counted.State(counted: counted, over: over, uncounted: uncounted))" : "red"
            }
        }

        func summary(
            _ settled: Rule.Application.Allocations.Settled,
            package: Swift.String,
            revision: Rule.Application.Allocations.Revision?
        ) -> Swift.String {
            let line: Swift.String
            switch settled {
            case .failed:
                line = "notrun: the scratch package does not build or run; the compiler's messages are above"

            case .stopped(let reason):
                line = "\(verdict(settled)): \(reason)"

            case .notbuilt(let broken, _):
                line = "notbuilt: \(package) depends on \(broken.joined(separator: ", ")), which does not compile"

            case .ran:
                let reasoned = recorded == 0 ? "" : ", \(recorded) with a recorded reason"
                switch verdict(settled) {
                case "green":
                    line = "green: \(counted) calls counted in a release build, every count held\(reasoned), \(absent) public declarations are not on this platform"

                case "empty":
                    line = "empty: no public call of \(package) was counted\(reasoned), \(absent) public declarations are not on this platform"

                default:
                    let reasons = failed.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
                    let tool = toolFailed == 0 ? "" : " (\(reasons))"
                    let lost = unwritten.isEmpty ? "" : ", \(written) with a hand-written call and no count (\(unwritten[0]))"
                    line =
                        "red: \(counted) calls counted, \(over) over, \(uncounted) public declarations not counted without a recorded reason: "
                        + "\(hand) to count by hand, \(toolFailed) the tool failed on\(tool)\(lost)\(reasoned)"
                }
            }
            return revision.map { "\(line); \(package) \($0.text)" } ?? line
        }
    }
#endif
