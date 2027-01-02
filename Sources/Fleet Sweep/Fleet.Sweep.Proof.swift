#if Command
    import Cardinal
    package import Fleet
    import Fleet_Composition
    package import Sweep

    extension Fleet.Sweep {
        package enum Proof: Swift.Sendable, Swift.Hashable {
            case tests(ran: Swift.Int, passed: Swift.Int)
            case builds(because: Swift.String)
        }
    }

    extension Fleet.Sweep.Proof {
        package static let undeclared = Self.builds(because: "its manifest declares no test target")

        package static let elsewhere = Self.builds(because: "each of its test files compiles on another platform only")

        package static let gated = Self.builds(because: "each of its tests stands behind a trait its manifest does not enable by default, or another condition that is false here")

        package init?(log: Swift.String) {
            guard let counted = Fleet.Composition.Log.tests(in: log), counted > 0 else { return nil }
            let events = Fleet.Composition.Log.plain(log).split(separator: "\n").compactMap { Fleet.Sweep.Reason.test(Swift.String($0)) }
            let skipped = events.count { $0.event == .skipped }
            let unmeasured = Fleet.Composition.Log.unmeasured(in: log)
            let failed = Swift.Set(events.filter { $0.event == .failed }.map(\.name)).subtracting(unmeasured).count
            self.init(counted: counted, skipped: skipped, failed: failed, unmeasured: unmeasured.count)
        }

        package init?(modules: [Fleet.Sweep.XUnit.Module]) {
            self.init(
                counted: Fleet.Sweep.sum(modules.map(\.tests)),
                skipped: Fleet.Sweep.sum(modules.map(\.skipped)),
                failed: Fleet.Sweep.sum(modules.map(\.failed))
            )
        }

        init?(counted: Swift.Int, skipped: Swift.Int, failed: Swift.Int, unmeasured: Swift.Int = 0) {
            guard counted > 0 else { return nil }
            let ran = Fleet.Sweep.rest(of: counted, without: [skipped, unmeasured])
            self =
                ran > 0
                ? .tests(ran: ran, passed: Fleet.Sweep.rest(of: ran, without: [failed]))
                : .builds(because: unmeasured > 0 ? "none of its \(counted) tests ran and could be measured" : "each of its \(counted) tests is skipped on this platform")
        }

        package func excusing(_ count: Swift.Int) -> Self {
            guard case .tests(let ran, let passed) = self, Fleet.Sweep.rest(of: ran, without: [passed]) <= count else { return self }
            let counted = Fleet.Sweep.rest(of: ran, without: [count])
            return counted > 0 ? .tests(ran: counted, passed: counted) : .builds(because: "each test that ran is one census lists as a difference")
        }

        package static func apart(listed: Swift.Int, unpassed: [Sweep::Sweep.Unpassed], excused: Swift.Int) -> Self {
            let ran = Fleet.Sweep.rest(of: listed, without: [unpassed.count { $0.outcome == .skipped }])
            return Self.tests(ran: ran, passed: Fleet.Sweep.rest(of: ran, without: [excused])).excusing(excused)
        }

        package static func + (first: Self, second: Self) -> Self {
            switch (first, second) {
            case (.tests(let ran, let passed), .tests(let more, let good)): .tests(ran: Fleet.Sweep.sum([ran, more]), passed: Fleet.Sweep.sum([passed, good]))
            case (.tests, .builds): first
            case (.builds, _): second
            }
        }
    }

    extension Sweep::Sweep.Result {
        package func proved(by proof: Fleet.Sweep.Proof?) -> Self {
            var result = self
            switch proof {
            case .tests(let ran, let passed):
                result.tests = Cardinal(UInt(clamping: ran))
                result.passed = Cardinal(UInt(clamping: passed))

            case .builds(let reason):
                result.untested = reason

            case nil: break
            }
            guard !result.proves else { return result }
            result.state = .notrun
            result.detail = "it builds, but no test is known to have run, and nothing says why: \(detail)"
            return result
        }
    }
#endif
