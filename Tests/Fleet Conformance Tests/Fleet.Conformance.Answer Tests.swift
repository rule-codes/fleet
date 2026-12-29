#if Command
    import Path
    import Fleet
    import Fleet_Conformance
    import Testing

    @Suite struct `Fleet.Conformance.Answer Tests` {
        @Test func `each answer has a word of its own`() {
            #expect(([.holds, .missing, .unavailable, .absent, .unknown("why")] as [Fleet.Conformance.Answer]).map(\.spelled) == ["holds", "missing", "unavailable", "absent", "unknown"])
        }

        @Test func `an unknown answer about a type that was given is not broken, with its module, its owner or its own name`() {
            let answer = Fleet.Conformance.Answer.unknown("requires that 'Second' conform to 'Key'")
            #expect(answer.broken)
            for given in ["Second", "Kit::Second", "Kit::First.Second"] { #expect(!answer.broken(given: [given]), "\(given)") }
            #expect(answer.broken(given: ["Kit::Second.First"]))
            #expect(!Fleet.Conformance.Answer.unknown("requires that 'First.Second' conform to 'Key'").broken(given: ["Kit::First.Second"]))
        }

        @Test func `a conformance that the type marks unavailable is an answer, and one of another type is not`() throws {
            let subject = try #require(Fleet.Conformance.Reading("public struct A<T> { public struct `B C` {} }", file: "A.swift").resolved.last)
            for name in Fleet.Conformance.Name.allCases {
                let question = Fleet.Conformance.Question(subject: subject, conformance: name, type: "Kit::A<Swift.Int>.`B C`")
                func answer(_ message: Swift.String) -> Fleet.Conformance.Answer? {
                    .reading([.init(file: "A.swift", line: 1, error: true, message: message)], question: question)
                }
                let own = "conformance of 'A<T>.`B C`' to '\(name.spelled)' is unavailable"
                #expect(answer(own) == .unavailable)
                #expect(answer(own + ": it reads in the task that made it") == .unavailable)
                #expect(answer(own)?.broken == false)
                let other = "conformance of '`B C`.D' to '\(name.spelled)' is unavailable"
                #expect(answer(other) == .unknown(other))
            }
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
