#if Command
    import Fleet
    import Fleet_Fork
    import Testing

    @Suite struct `Fleet.Fork.Review Tests` {
        @Test func `a gap is accepted by its subject, or by its kind where it has no subject, and what accepts none is stale`() {
            let named = Fleet.Fork.Difference(kind: .fallback, subject: "a", number: 1, text: "a")
            let other = Fleet.Fork.Difference(kind: .fallback, subject: "b", number: 2, text: "b")
            func review(_ gaps: [Swift.String], _ differences: [Fleet.Fork.Difference]) -> Fleet.Fork.Review<Swift.String> {
                .init(gaps: gaps, differences: differences, kind: { _ in .fallback }, subjects: { $0.isEmpty ? nil : [$0] })
            }
            #expect(review(["a", "c"], [named, other]) == .init(accepted: ["a"], unlisted: ["c"], stale: [other]))
            #expect(review([""], [named, other]) == .init(accepted: [""]))
            #expect(review(["", "a"], []) == .init(unlisted: ["", "a"]))
        }
    }
#endif
