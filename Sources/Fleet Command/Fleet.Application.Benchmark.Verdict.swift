#if Command
    import Fleet

    extension Fleet.Application.Benchmark {
        enum Verdict: Swift.String, Swift.Sendable {
            case slower
            case faster
            case same
            case noisy
            case missing = "only on one side"
        }
    }

    extension Fleet.Application.Benchmark.Verdict {
        var spelled: Swift.String { rawValue }

        static let margin = 1.05

        init(before: Fleet.Application.Benchmark.Runs, after: Fleet.Application.Benchmark.Runs) {
            self =
                if after.median > before.median * Self.margin {
                    after.least > before.most ? .slower : .noisy
                } else if before.median > after.median * Self.margin {
                    before.least > after.most ? .faster : .noisy
                } else {
                    .same
                }
        }

        init(rounds: [Self]) {
            let first = rounds.first ?? .missing
            self = rounds.allSatisfy { $0 == first } ? first : rounds.contains(.missing) ? .missing : .noisy
        }
    }
#endif
