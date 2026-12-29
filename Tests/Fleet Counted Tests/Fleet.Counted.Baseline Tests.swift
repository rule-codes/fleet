#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Baseline Tests` {
        typealias Baseline = Fleet.Counted.Baseline

        static func baseline(_ counts: [Baseline.Call: Baseline.Count] = [:], reasons: [Baseline.Call: Swift.String] = [:]) -> Baseline {
            .init(commit: nil, counts: counts, reasons: reasons)
        }

        static let run = Baseline.Call(target: "Kit", call: "Kit.run(_:Int)", labels: "Kit.run(_:)")

        @Test
        func `a call the original counted on the same values has its count`() {
            let baseline = Self.baseline([Self.run: .init(count: 3, values: "1")])
            #expect(baseline.original(of: Self.run, alone: [], on: "1") == .counted(3))
            #expect(baseline.original(of: Self.run, alone: [], on: "2") == .uncounted("it could not be called there on the same values"))
        }

        @Test
        func `a call the original did not count has the reason kept for it`() {
            let baseline = Self.baseline(reasons: [Self.run: "it traps"])
            #expect(baseline.original(of: Self.run, alone: [], on: "1") == .uncounted("it traps"))
        }

        @Test
        func `an original that could not be counted answers every call with that`() {
            let baseline = Baseline(commit: nil, counts: [Self.run: .init(count: 3, values: "1")], unavailable: "it does not build")
            #expect(baseline.original(of: Self.run, alone: [], on: "1") == .uncounted("it does not build"))
        }

        @Test
        func `a call the original lacks is a missing overload, unless its labels stand alone`() {
            let baseline = Self.baseline()
            #expect(baseline.original(of: Self.run, alone: [], on: "") == .lacksOverload("Kit.run(_:Int)"))
            #expect(baseline.original(of: Self.run, alone: ["Kit.run(_:)"], on: "") == .lacks)
        }

        @Test
        func `a call is found under its name with a module, the first of several by name`() {
            let qualified = ["B", "A"].map { Baseline.Call(target: "Kit", call: "\($0)::Kit.run(_:Int)", labels: "\($0)::Kit.run(_:)") }
            let baseline = Self.baseline(Swift.Dictionary(uniqueKeysWithValues: qualified.map { ($0, .init(count: 1, values: "")) }))
            #expect(baseline.same(as: Self.run, alone: []) == qualified[1])
        }

        @Test
        func `a call of another target is another call`() {
            let other = Baseline.Call(target: "Mall", call: Self.run.call, labels: Self.run.labels)
            #expect(Self.baseline([other: .init(count: 1, values: "")]).same(as: Self.run, alone: ["Kit.run(_:)"]) == nil)
        }

        @Test
        func `a call whose clause changed is found by its signature when that stands alone`() {
            let clauses = ["Kit.run(_:T) where T: A", "Kit.run(_:U) where U: A"].map { Baseline.Call(target: "Kit", call: $0, labels: "Kit.run(_:)") }
            let baseline = Self.baseline(reasons: [clauses[0]: "", clauses[1]: ""])
            let call = Baseline.Call(target: "Kit", call: "Kit.run(_:T) where T: B", labels: "Kit.run(_:)")
            #expect(baseline.same(as: call, alone: ["Kit.run(_:T)"]) == clauses[0])
            #expect(baseline.same(as: call, alone: []) == nil)
        }

        @Test
        func `a call whose types changed is found by its labels when both sides have one such call`() {
            let old = Baseline.Call(target: "Kit", call: "Kit.run(_:UInt)", labels: "Kit.run(_:)")
            #expect(Self.baseline([old: .init(count: 1, values: "")]).same(as: Self.run, alone: ["Kit.run(_:)"]) == old)
            #expect(Self.baseline([old: .init(count: 1, values: "")]).same(as: Self.run, alone: []) == nil)
            let second = Baseline.Call(target: "Kit", call: "Kit.run(_:String)", labels: "Kit.run(_:)")
            #expect(Self.baseline(reasons: [old: "", second: ""]).same(as: Self.run, alone: ["Kit.run(_:)"]) == nil)
        }

        @Test
        func `a call named without labels has its name for them`() {
            #expect(Baseline.Call(target: "Kit", call: "Kit.size").labels == "Kit.size")
            #expect(Baseline.Call(target: "Kit", call: "Kit.run(_:T) where T: A").signature == "Kit.run(_:T)")
        }
    }
#endif
