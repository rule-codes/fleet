#if Command
    import Fleet
    import Fleet_Source
    import Testing

    @Suite struct `Fleet.Source.Repaired Tests` {
        @Test func `what a repair did is listed in order`() {
            let repaired = Fleet.Source.Repaired(
                rewritten: ["b", "a"],
                added: ["d", "c"],
                deleted: ["f", "e"],
                moved: [.init(from: "h", to: "a"), .init(from: "g", to: "z"), .init(from: "g", to: "y")],
                declined: [.init(file: "j", reason: "a"), .init(file: "i", reason: "z"), .init(file: "i", reason: "y")]
            )
            #expect(repaired.rewritten == ["a", "b"])
            #expect(repaired.added == ["c", "d"])
            #expect(repaired.deleted == ["e", "f"])
            #expect(repaired.moved == [.init(from: "g", to: "y"), .init(from: "g", to: "z"), .init(from: "h", to: "a")])
            #expect(repaired.declined == [.init(file: "i", reason: "y"), .init(file: "i", reason: "z"), .init(file: "j", reason: "a")])
        }

        @Test func `each kind of change counts, and a declined file does not`() {
            #expect(Fleet.Source.Repaired(rewritten: ["a"], declined: []).changed)
            #expect(Fleet.Source.Repaired(rewritten: [], added: ["a"], declined: []).changed)
            #expect(Fleet.Source.Repaired(rewritten: [], deleted: ["a"], declined: []).changed)
            #expect(Fleet.Source.Repaired(rewritten: [], moved: [.init(from: "a", to: "b")], declined: []).changed)
            #expect(!Fleet.Source.Repaired(rewritten: [], declined: [.init(file: "a", reason: "r")]).changed)
        }

        @Test func `a refusal says why`() {
            #expect("\(Fleet.Source.Repaired.Refusal("the file moved"))" == "the file moved")
        }
    }
#endif
