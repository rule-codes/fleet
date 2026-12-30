#if Command
    package import Fleet
    internal import Fleet_Sweep

    extension Fleet.Fork.Oracle {
        package struct Together: Swift.Equatable {
            package let tests: Listing
            package private(set) var rounds: Swift.Int = 0
            private var failed: [Swift.String: Swift.Int] = [:]

            package init(_ tests: Listing) {
                self.tests = tests
            }
        }
    }

    extension Fleet.Fork.Oracle.Together {
        package static let turns: Swift.ClosedRange<Swift.Int> = 1...10

        package static let most: Swift.Int = turns.upperBound

        package func failures(of test: Swift.String) -> Swift.Int { failed[test] ?? 0 }

        package func isOver(for sought: Fleet.Fork.Oracle.Listing) -> Swift.Bool {
            rounds >= Self.most || sought.tests.allSatisfy { failures(of: $0) > 0 }
        }

        package mutating func take(reports: [Swift.String], spread: Swift.Set<Swift.String> = []) {
            rounds += 1
            let found = Fleet.Sweep.XUnit.failures(in: reports).filter { !Fleet.Fork.Oracle.isNamed($0, in: spread) }
            for test in tests.failed(found).tests { failed[test, default: 0] &+= 1 }
        }
    }
#endif
