#if Command
    internal import Source
    internal import Source_Swift
    import Git
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        struct Tally: Sendable {
            var counted = 0
            var over = 0
            var missing: [Swift.String] = []
            var absent = 0
            var recorded = 0
            var unwritten: [Swift.String] = []
            var compared = 0
            var lacking = 0
            var incomparable = 0
        }
    }

    extension Fleet.Application.Allocations.Tally {
        func missing(by cause: Source::Source.Swift.Plan.Refusal.Cause) -> [Swift.String] {
            missing.filter { Source::Source.Swift.Plan.Refusal.Cause(reason: $0) == cause }
        }

        mutating func take(uncounted reason: Swift.String, recorded isRecorded: Swift.Bool) {
            if isRecorded { recorded += 1 } else { missing.append(reason) }
        }

        mutating func take(_ original: Fleet::Fleet.Counted.Original?) {
            switch original {
            case .counted: compared += 1
            case .lacks, .lacksOverload: lacking += 1
            case .uncounted: incomparable += 1
            case nil: break
            }
        }

        func comparison(_ baseline: Fleet::Fleet.Counted.Baseline) -> Swift.String {
            let at = baseline.commit.map { " at \($0.description.prefix(12))" } ?? ""
            let why = baseline.unavailable.map { ": \($0)" } ?? ""
            return "a fork: \(compared) calls compared with the original\(at), \(lacking) it lacks and \(incomparable) not counted in it held to zero rule\(why)"
        }

        func verdict(_ settled: Fleet.Application.Allocations.Settled) -> Swift.String {
            switch settled {
            case .failed: "notrun"
            case .stopped: "red"
            case .part: "part"
            case .notbuilt: "notbuilt"
            case .ran: unwritten.isEmpty ? "\(Fleet::Fleet.Counted.State(counted: counted, over: over, uncounted: missing.count))" : "red"
            }
        }

        func summary(
            _ settled: Fleet.Application.Allocations.Settled,
            package: Swift.String,
            revision: Fleet.Application.Allocations.Revision?
        ) -> Swift.String {
            let line: Swift.String
            switch settled {
            case .failed:
                line = "notrun: the scratch package does not build or run; the compiler's messages are above"

            case .stopped(let reason):
                line = "\(verdict(settled)): \(reason)"

            case .part(let left):
                line = "part: \(counted) calls counted, \(over) over, \(missing.count) public declarations not counted without a recorded reason; \(left.count) targets are left"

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
                    let failed = missing(by: .tool)
                    let reasons = Swift.Dictionary(grouping: failed) { $0 }.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.count)" }.joined(separator: ", ")
                    let tool = failed.isEmpty ? "" : " (\(reasons))"
                    let lost = unwritten.first.map { ", \(missing(by: .written).count) with a hand-written call and no count (\($0))" } ?? ""
                    line =
                        "red: \(counted) calls counted, \(over) over, \(missing.count) public declarations not counted without a recorded reason: "
                        + "\(missing(by: .hand).count) to count by hand, \(failed.count) the tool failed on\(tool)\(lost)\(reasoned)"
                }
            }
            return revision.map { "\(line); \(package) \($0.text)" } ?? line
        }
    }
#endif
