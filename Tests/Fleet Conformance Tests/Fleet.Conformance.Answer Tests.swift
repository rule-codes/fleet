#if Command
    import Path
    import Fleet
    import Fleet_Conformance
    import Testing

    @Suite struct `Fleet.Conformance.Answer Tests` {
        @Test func `each answer has a word of its own`() {
            #expect(([.holds, .missing, .absent, .unknown("why")] as [Fleet.Conformance.Answer]).map(\.spelled) == ["holds", "missing", "absent", "unknown"])
        }

        @Test func `an unknown answer about a type that was given is not broken, with its module, its owner or its own name`() {
            let answer = Fleet.Conformance.Answer.unknown("requires that 'Second' conform to 'Key'")
            #expect(answer.broken)
            for given in ["Second", "Kit::Second", "Kit::First.Second"] { #expect(!answer.broken(given: [given]), "\(given)") }
            #expect(answer.broken(given: ["Kit::Second.First"]))
            #expect(!Fleet.Conformance.Answer.unknown("requires that 'First.Second' conform to 'Key'").broken(given: ["Kit::First.Second"]))
        }

        @Test func `a warning that is no absence answers nothing`() throws {
            let subject = try #require(Fleet.Conformance.Reading("public struct A {}", file: "A.swift").resolved.first)
            let question = Fleet.Conformance.Question(subject: subject, conformance: .sendable, type: "Kit::A")
            #expect(Fleet.Conformance.Answer.reading([.init(file: "A.swift", line: 1, error: false, message: "unused")], question: question) == nil)
            let absent = Fleet.Conformance.Diagnostic(file: "A.swift", line: 1, error: true, message: "absent on this platform")
            #expect(Fleet.Conformance.Answer.reading([absent], question: question) == .unknown("absent on this platform"))
        }
    }
#endif
