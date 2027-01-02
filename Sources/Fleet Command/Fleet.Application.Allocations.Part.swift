#if Command
    internal import Source
    internal import Source_Identity
    import Git
    import JSON
    import Product_Macro
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite

    extension Fleet.Application.Allocations {
        @Memberwise
        struct Part {
            let target: Swift.String
            var results: [Counting.Result] = []
            var missing: [(declaration: Swift.String, reason: Swift.String, message: Swift.String?)] = []
            var failures: [Swift.String] = []
            var absent: Swift.Int = 0
            var growth: [Counting.Growth] = []
            var unsized: [(declaration: Swift.String, reason: Swift.String)] = []
            var baseline: Fleet::Fleet.Counted.Baseline? = nil
            let places: [Swift.String: Source::Source.Identity]
            let spoken: [Swift.String: Swift.String]
            let alone: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Application.Allocations.Part {
        init(_ counting: Fleet.Application.Allocations.Counting) {
            self.init(
                target: counting.library.target,
                results: counting.results,
                missing: counting.uncounted,
                failures: counting.failures,
                absent: counting.absent.count,
                growth: counting.growth,
                unsized: counting.unsized,
                places: counting.places,
                spoken: counting.spoken,
                alone: counting.alone
            )
        }
    }

    extension Fleet.Application.Allocations.Part {
        typealias Amounts = Benchmark.Suite.Growth.Amounts

        func kept(as key: Swift.String) -> Swift.String {
            func pair(_ small: Amounts, _ large: Amounts) -> JSON { .array([Self.json(small), Self.json(large)]) }
            var compared: [(Swift.String, JSON)] = []
            if let baseline {
                compared.append(("baseline", .string(baseline.kept)))
                if let commit = baseline.commit { compared.append(("baseline commit", .string("\(commit)"))) }
            }
            return JSON.object(
                compared + [
                    ("key", .string(key)),
                    (
                        "results",
                        .array(
                            results.map {
                                .object([
                                    ("call", .string($0.call)), ("count", .number($0.count)), ("expected", .number($0.expected)), ("by hand", .bool($0.byHand)),
                                    ("named", .string($0.named.call)), ("labels", .string($0.named.labels)), ("values", .string($0.values)),
                                ])
                            }
                        )
                    ),
                    (
                        "missing",
                        .array(
                            missing.map { row in
                                .object(
                                    [("declaration", .string(row.declaration)), ("reason", .string(row.reason))] + (row.message.map { [("message", .string($0))] } ?? [])
                                )
                            }
                        )
                    ),
                    ("failures", .array(failures.map { .string($0) })),
                    ("absent", .number(absent)),
                    (
                        "growth",
                        .array(
                            growth.map { row in
                                .object(
                                    [("call", .string(row.call)), ("alone", pair(row.small, row.large))]
                                        + (row.product.map { [("product", pair($0.small, $0.large))] } ?? [])
                                )
                            }
                        )
                    ),
                    ("unsized", .array(unsized.map { .object([("declaration", .string($0.declaration)), ("reason", .string($0.reason))]) })),
                ]
            ).serialize()
        }

        init?(kept text: Swift.String, as key: Swift.String, of counting: Fleet.Application.Allocations.Counting) {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(text)
            } catch {
                return nil
            }
            guard Swift.String(document["key"] as JSON?) == key, let results = document["results"].array, let missing = document["missing"].array,
                let failures = document["failures"].array, let absent = Swift.Int(document["absent"]), let growth = document["growth"].array,
                let unsized = document["unsized"].array
            else { return nil }
            let target = counting.library.target
            self.init(target: target, places: counting.places, spoken: counting.spoken, alone: counting.alone)
            self.absent = absent
            if let compared = Swift.String(document["baseline"] as JSON?) {
                let commit = Swift.String(document["baseline commit"] as JSON?).flatMap { Git::Git.Object.ID(rawValue: $0) }
                guard let baseline = Fleet::Fleet.Counted.Baseline(kept: compared, commit: commit) else { return nil }
                self.baseline = baseline
            }
            for row in results {
                guard let call = Swift.String(row["call"] as JSON?), let count = Swift.Int(row["count"]), let expected = Swift.Int(row["expected"]),
                    let byHand = Swift.Bool(row["by hand"]), let named = Swift.String(row["named"] as JSON?),
                    let labels = Swift.String(row["labels"] as JSON?), let values = Swift.String(row["values"] as JSON?)
                else { return nil }
                self.results.append(
                    .init(
                        call: call,
                        count: count,
                        expected: expected,
                        byHand: byHand,
                        key: call,
                        named: .init(target: target, call: named, labels: labels),
                        values: values
                    )
                )
            }
            for row in missing {
                guard let declaration = Swift.String(row["declaration"] as JSON?), let reason = Swift.String(row["reason"] as JSON?) else { return nil }
                self.missing.append((declaration, reason, Swift.String(row["message"] as JSON?)))
            }
            for row in failures {
                guard let failure = Swift.String(row as JSON?) else { return nil }
                self.failures.append(failure)
            }
            for row in growth {
                guard let call = Swift.String(row["call"] as JSON?), let alone = Self.pair(row["alone"]) else { return nil }
                self.growth.append((call, alone.small, alone.large, Self.pair(row["product"])))
            }
            for row in unsized {
                guard let declaration = Swift.String(row["declaration"] as JSON?), let reason = Swift.String(row["reason"] as JSON?) else { return nil }
                self.unsized.append((declaration, reason))
            }
        }

        private static func json(_ amounts: Amounts) -> JSON {
            .array(([amounts.size, amounts.calls, amounts.bytes] + (amounts.instructions.map { [$0] } ?? [])).map { .number($0) })
        }

        private static func pair(_ row: JSON) -> (small: Amounts, large: Amounts)? {
            guard let both = row.array, both.count == 2, let small = Self.amounts(both[0]), let large = Self.amounts(both[1]) else { return nil }
            return (small, large)
        }

        private static func amounts(_ row: JSON) -> Amounts? {
            var numbers = Swift.ArraySlice((row.array ?? []).compactMap { Swift.Int($0) })
            guard numbers.count <= 4, let size = numbers.popFirst(), let calls = numbers.popFirst(), let bytes = numbers.popFirst() else { return nil }
            return .init(size: size, calls: calls, bytes: bytes, instructions: numbers.first)
        }
    }
#endif
