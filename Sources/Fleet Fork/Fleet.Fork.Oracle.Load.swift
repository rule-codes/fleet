#if Command
    package import Fleet
    package import Fleet_Sweep

    extension Fleet.Fork.Oracle {
        package struct Load: Swift.Sendable, Swift.Equatable {
            package private(set) var pending: Listing
            package private(set) var failed: Listing = .init(tests: [])
            package private(set) var failures: [Fleet.Sweep.XUnit.Failure] = []
            package private(set) var runs: Swift.Int = 0
            private var results: [Swift.String: Swift.Int] = [:]

            package init(_ tests: Listing) {
                pending = tests
            }
        }
    }

    extension Fleet.Fork.Oracle.Load {
        package static let tries: Swift.ClosedRange<Swift.Int> = 1...3

        package static let most: Swift.Int = tries.upperBound

        package static let more: Swift.Int = 20

        package static let limit: Swift.Duration = .seconds(1200)

        package var isOver: Swift.Bool { pending.tests.isEmpty || runs >= Self.most }

        package func results(of test: Swift.String) -> Swift.Int { results[test] ?? 0 }

        package func isOver(for sought: Fleet.Fork.Oracle.Listing, more: Swift.Int = Self.more) -> Swift.Bool {
            runs &- Self.most >= more || !sought.tests.contains(where: pending.tests.contains)
        }

        package static func isLate(spent: Swift.Duration, last: Swift.Duration, limit: Swift.Duration = Self.limit) -> Swift.Bool {
            let (total, isOver) = spent.attoseconds.addingReportingOverflow(last.attoseconds)
            return isOver || total >= limit.attoseconds
        }

        package static func counts(of test: Swift.String, fork: Self, original: Self) -> Swift.String {
            "the fork failed \(fork.failed.tests.contains(test) ? 2 : 1) of \(1 &+ fork.results(of: test)) runs, "
                + "the original \(original.failed.tests.contains(test) ? 1 : 0) of \(original.results(of: test))"
        }

        package mutating func take(
            reports: [Swift.String],
            spread: Swift.Set<Swift.String> = [],
            isLossFailure: Swift.Bool = false
        ) {
            runs += 1
            let lost = Swift.Set(pending.missing(in: reports).tests)
            let found = Fleet.Sweep.XUnit.failures(in: reports).filter { !Fleet.Fork.Oracle.isNamed($0, in: spread) }
            let again = Swift.Set(pending.failed(found).tests).union(isLossFailure ? lost : [])
            let taken = Fleet.Fork.Oracle.Listing(tests: pending.tests.filter(again.contains))
            failures += found.filter { !taken.unfailed([$0]).contains($0) }
            if isLossFailure { failures += taken.missing(in: reports).failures(message: "it gave no result in a run of the whole suite") }
            for test in pending.tests where !lost.contains(test) || again.contains(test) { results[test, default: 0] &+= 1 }
            failed.tests += taken.tests
            pending.tests.removeAll(where: again.contains)
        }
    }
#endif
