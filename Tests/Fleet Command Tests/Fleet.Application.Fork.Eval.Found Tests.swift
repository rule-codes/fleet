#if Command
    import Fleet
    import Fleet_Fork
    import JSON
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Fork.Eval.Found Tests` {
        @Test
        func `a benchmark that the time did not reach leaves what was measured before it`() {
            let found = Fleet.Application.Fork.Eval.Found([
                ("a", .success(.init([.allocations: 4])), .success(.init([.allocations: 6]))),
                ("b", .success(.init([.allocations: 4])), .failure(.process("the time was up"))),
                ("c", .failure(.process("the time was up")), .success(.init())),
            ])
            #expect(found.measures == [.init(suite: "a", metric: .allocations, before: 4, after: 6)])
            #expect(found.unmeasured.map(\.suite) == ["b", "c"])
            #expect(found.unmeasured.map(\.reason).allSatisfy { $0.contains("the time was up") })
        }

        @Test
        func `a count above the limit is counted again, and is a measure only where it is steady`() async {
            typealias Found = Fleet.Application.Fork.Eval.Found
            func pair(_ suite: Swift.String, _ before: Swift.Int, _ after: Swift.Int) -> Found.Pair {
                (suite, .success(.init([.instructions: before])), .success(.init([.instructions: after])))
            }
            var found = Found([pair("spreads", 400, 1_600), pair("gap", 101, 201), pair("near", 100, 100), pair("late", 100, 200)])
            var rounds: [[Swift.String]] = []
            await found.recount(reached: .init(comparison: .null, on: "linux", under: .tests)) { named in
                rounds.append(named)
                return [
                    pair("spreads", rounds.count == 1 ? 1_500 : 500, 500), pair("gap", 100, 200),
                    ("late", .success(.init()), .failure(.process("the time was up"))),
                ]
            }
            #expect(rounds.first == ["gap", "late", "spreads"])
            #expect(rounds.dropFirst().allSatisfy { $0 == ["gap", "spreads"] })
            #expect(rounds.count == Found.recounts)
            #expect(found.measures.map(\.suite) == ["gap", "near"])
            #expect(found.measures.map(\.before) == [100, 100])
            #expect(found.measures.map(\.after) == [200, 100])
            #expect(found.unsteady.map(\.suite) == ["spreads"])
            #expect(found.unmeasured.map(\.suite) == ["late"])
        }

        @Test
        func `a load that gave no measure always says why`() {
            typealias Eval = Fleet.Application.Fork.Eval
            let found = Eval.Found([("a", .success(.init()), .success(.init())), ("b", .success(.init()), .success(.init()))])
            #expect(found.measures.isEmpty)
            #expect(found.unmeasured.map(\.suite) == ["a", "b"])
            #expect(found.reason(under: .tests) == nil)
            #expect(Eval.said(found.unmeasured).hasPrefix("a and 1 more: no count of it"))
            let absent = Eval.Found(absent: "the original has no benchmarks")
            #expect(absent.reason(under: .benchmarks)?.reason == "the original has no benchmarks")
            #expect(Eval.Found().reason(under: .package)?.reason.isEmpty == false)
        }
    }
#endif
