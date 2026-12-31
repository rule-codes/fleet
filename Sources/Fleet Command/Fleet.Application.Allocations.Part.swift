#if Command
    import JSON
    import Product_Macro
    import Fleet
    import Fleet_Counted
    import Fleet_Reason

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
            let places: [Swift.String: Fleet::Fleet.Reason.Place]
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
                alone: counting.alone
            )
        }
    }

    extension Fleet.Application.Allocations.Part {
        typealias Amounts = Fleet::Fleet.Counted.Outcome.Grown.Amounts

        func kept(as key: Swift.String) -> Swift.String {
            func pair(_ small: Amounts, _ large: Amounts) -> JSON { .array([Self.json(small), Self.json(large)]) }
            return JSON.object([
                ("key", .string(key)),
                (
                    "results",
                    .array(
                        results.map {
                            .object([("call", .string($0.call)), ("count", .number($0.count)), ("expected", .number($0.expected)), ("by hand", .bool($0.byHand))])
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
            ]).serialize()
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
            self.init(target: target, places: counting.places, alone: counting.alone)
            self.absent = absent
            for row in results {
                guard let call = Swift.String(row["call"] as JSON?), let count = Swift.Int(row["count"]), let expected = Swift.Int(row["expected"]),
                    let byHand = Swift.Bool(row["by hand"])
                else { return nil }
                self.results.append(
                    .init(call: call, count: count, expected: expected, byHand: byHand, key: call, named: .init(target: target, call: call), values: "")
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
            let numbers = (row.array ?? []).compactMap { Swift.Int($0) }
            guard numbers.count == 3 || numbers.count == 4 else { return nil }
            return .init(size: numbers[0], calls: numbers[1], bytes: numbers[2], instructions: numbers.dropFirst(3).first)
        }
    }
#endif
