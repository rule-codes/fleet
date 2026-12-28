#if Command
    import Git
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Obligation Tests` {
        static func one(_ kind: Fleet.Required.Kind, _ detail: Swift.String = "", line: Swift.Int = 1, state: Fleet.Required.Obligation.State = .unmet) -> Fleet.Required.Obligation {
            .init(declaration: "f()", kind: kind, detail: detail, file: "Sources/Kit/A.swift", line: line, place: "T.swift", state: state)
        }

        static let test = Fleet.Required.Test(name: "one", file: "T.swift", line: 1, uses: [])

        @Test func `the advice says for each kind what to write and where`() {
            #expect(
                [Self.one(.example, ", by its effect"), Self.one(.law, " of P"), Self.one(.trip, " of P"), Self.one(.refusal, "expect nil"), Self.one(.snapshot, "all")].map(\.advice) == [
                    "write one in \"T.swift\": call it and expect a known answer, by its effect",
                    "write one in \"T.swift\": run the law suite of P",
                    "write one in \"T.swift\": turn a value into a known text and back of P",
                    "write one in \"T.swift\": expect nil",
                    "write one in \"T.swift\": compare all with the whole text or list, written in the test",
                ]
            )
            #expect(Fleet.Required.Kind.allCases.map(\.spelled) == ["example", "law", "round trip", "refusal", "snapshot"])
        }

        @Test func `an obligation that is met breaks no rule, a snapshot breaks J3 and any other J1`() {
            #expect(Self.one(.example, state: .met(Self.test)).broken == nil)
            #expect(Self.one(.example, state: .elsewhere(Self.test)).broken == "J1")
            #expect(Self.one(.law).broken == "J1")
            #expect(Self.one(.snapshot).broken == "J3")
        }

        @Test func `a declaration counts once, by the worst of its obligations`() {
            let report = Fleet.Required.Report(
                obligations: [
                    Self.one(.example, state: .met(Self.test)), Self.one(.refusal, state: .elsewhere(Self.test)), Self.one(.law, state: .met(Self.test)),
                    Self.one(.example, line: 2, state: .met(Self.test)), Self.one(.example, line: 3), Self.one(.refusal, line: 3, state: .met(Self.test)), Self.one(.example, line: 4),
                ],
                strays: [],
                tests: []
            )
            #expect(report.declarations == (4, 1, 1, 2))
        }
    }
#endif
