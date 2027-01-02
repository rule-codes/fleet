#if Command
    import Cardinal
    import Guidance
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer
    import Testing

    @Suite struct `Fleet.Checkout.Answer Tests` {
        @Test func `an answer gives its release, its parts, the named texts and what is not judged`() throws {
            let answer = try Fleet.Checkout.Answer(
                """
                {"release":"host 1","past":2,
                 "parts":[
                   {"id":"sql","text":"The guide.","facts":["a store"],"guide":"sql/guide","home":false,"words":["query",1],"names":["Table"]},
                   {"id":"S1","text":"The judgement.","facts":[]}
                 ],
                 "named":[{"id":"N1","text":"Named."},{"id":"N2"},{"text":"No id."}],
                 "unknown":["F1",{"id":"F2","classes":["fork",1]},{"id":"F3"},{"classes":["fork"]}]}
                """
            )
            #expect(answer.release == "host 1")
            #expect(answer.past == 2)
            #expect(
                answer.parts == [
                    .init(
                        .init(id: "sql", text: "The guide.", facts: ["a store"]),
                        guide: "sql/guide",
                        isHome: false,
                        words: ["query"],
                        names: ["Table"]
                    ),
                    .init(.init(id: "S1", text: "The judgement.", facts: [])),
                ]
            )
            #expect(answer.parts.map(\.id) == ["sql", "S1"])
            #expect(answer.parts.map(\.text) == ["The guide.", "The judgement."])
            #expect(answer.parts.map(\.facts) == [["a store"], []])
            #expect(answer.named == [.init(id: "N1", text: "Named.", facts: [])])
            #expect(answer.unjudged == [.init(id: "F1"), .init(id: "F2", classes: ["fork"]), .init(id: "F3")])
        }

        @Test func `the parts at home are brought, a part by word with its word and its guide, and an owed one`() {
            let parts: [Fleet.Checkout.Answer.Part] = [
                .init(.init(id: "guide", text: "Guide.", facts: []), isHome: false),
                .init(.init(id: "home", text: "[H1]: At home.\n", facts: []), names: ["H1", "N1", "N2"]),
                .init(.init(id: "word", text: "By word.", facts: []), guide: "guide", isHome: false, words: [".filter"], names: ["N1"]),
            ]
            #expect(Fleet.Checkout.Answer.Part.brought(parts, by: ["let a = b"]).map(\.id) == ["home"])
            #expect(Fleet.Checkout.Answer.Part.brought(parts, by: ["b.filter { $0 }"]).map(\.id) == ["guide", "home", "word"])
            #expect(Fleet.Checkout.Answer.Part.brought(parts, by: []) { $0.id == "word" }.map(\.id) == ["guide", "home", "word"])
            #expect(parts[1].judgements == ["H1"])
            let named: [Guidance.Fitting] = [
                .init(id: "H1", text: "at home", facts: []),
                .init(id: "N1", text: "one", facts: []),
            ]
            #expect(Fleet.Checkout.Answer.Part.additions(to: parts, from: named).map { $0.map(\.id) } == [[], ["N1"], []])
            let shown = Fleet.Checkout.Answer.Part.additions(to: parts, from: named) { $0 == "N1" }
            #expect(shown == [[], [], []])
        }

        @Test func `a judgement named twice is added once, with the words it is named with first`() {
            let parts: [Fleet.Checkout.Answer.Part] = [.init(.init(id: "home", text: "At home.", facts: []), names: ["N1"])]
            let named: [Guidance.Fitting] = [.init(id: "N1", text: "one", facts: []), .init(id: "N1", text: "two", facts: [])]
            #expect(Fleet.Checkout.Answer.Part.additions(to: parts, from: named).map { $0.map(\.text) } == [["one"]])
        }

        @Test func `an answer without the later fields has none of them`() throws {
            let answer = try Fleet.Checkout.Answer(#"{"parts":[],"past":0}"#)
            #expect(answer.release == nil)
            #expect(answer.parts.isEmpty && answer.named.isEmpty && answer.unjudged.isEmpty)
        }

        @Test(arguments: ["not json", "{}"])
        func `a text that is no answer is refused, and the refusal says so`(text: Swift.String) {
            let error = #expect(throws: Fleet.Error.self) { try Fleet.Checkout.Answer(text) }
            #expect(error.map { "\($0)" }?.contains("no guidance was received: the answer is not the JSON form of an answer: ") == true)
        }
    }
#endif
