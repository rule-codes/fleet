#if Command
    import Fleet
    import Fleet_Fork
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
