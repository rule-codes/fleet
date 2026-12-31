#if Command
    import Git
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.Fallback Tests` {
        typealias Accepted = Fleet.Fork.Accepted
        typealias Fallback = Fleet.Fork.Fallback
        typealias Oracle = Fleet.Fork.Oracle
        typealias Surface = Fleet.Fork.Surface

        static let accepted = Accepted(
            readme: """
                ## What differs from it

                - missing `Box.value`: Swift does not take this.
                - fallback `Box.parse`: a text in UTF-16,
                  rule-codes/box#7.
                - fallback Box.other: no code span.
                """
        )

        static let subject = Oracle.Subject(
            repository: .init(owner: "rule-forks", name: "a-b"),
            revision: Git.Object.ID(rawValue: "abc0000000000000000000000000000000000000")!,
            upstream: "https://github.com/a/b",
            matches: "1.2.3"
        )

        static func fallback(_ standing: Fallback.Standing) -> [Fallback] {
            accepted.fallbacks.map { Fallback(difference: $0, standing: standing) }
        }

        @Test func `a fallback item is a kind of its own, with its subject and its whole text`() {
            #expect(
                Self.accepted.fallbacks == [
                    .init(kind: .fallback, subject: "Box.parse", line: 4, text: "- fallback `Box.parse`: a text in UTF-16, rule-codes/box#7.")
                ]
            )
            #expect(Self.accepted.unchecked.map(\.line) == [6])
            for fallback in [Fallback.Standing.unnamed, .open("rule-codes/box#7")].flatMap(Self.fallback) {
                #expect(fallback.message == "README line 4: \(fallback.standing.message): - fallback `Box.parse`: a text in UTF-16, rule-codes/box#7.")
            }
        }

        @Test func `a fallback item accepts no gap and is no listed difference without one, and a missing item is read as before`() {
            let missing = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.value", message: "")
            let parse = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.parse", message: "")
            let surface = Self.accepted.review([missing, parse])
            #expect(surface.accepted == [missing])
            #expect(surface.unlisted == [parse])
            #expect(surface.stale.isEmpty)
            #expect(Self.accepted.review([Surface.Gap]()).stale.map(\.subject) == ["Box.value"])
            #expect(Self.accepted.review([Oracle.Gap]()).stale.isEmpty)
        }

        @Test func `a fork with a fallback is not finished, with each item named, and one without says nothing`() {
            #expect(
                Fallback.summary(Self.fallback(.open("rule-codes/box#7")), of: Self.subject)
                    == "rule-forks/a-b: not finished: it falls back to the upstream's engine in `Box.parse`"
            )
            #expect(Fallback.summary([], of: Self.subject) == nil)
        }

        @Test func `an open or unread issue is no finding, and a closed, foreign or absent one is`() {
            let issue = "rule-codes/box#7"
            let standings: [Fallback.Standing] = [.open(issue), .unread(issue), .closed(issue), .foreign(issue), .unnamed]
            #expect(standings.map(\.fails) == [false, false, true, true, true])
            for standing in standings {
                let written = Self.fallback(standing).map { $0.json(of: Self.subject) }
                #expect(written.map { Swift.String($0["kind"]) } == ["fallback"])
                #expect(written.map { Swift.Bool($0["listed"]) } == [!standing.fails])
                #expect(written.map { Swift.String($0["symbol"]) } == ["Box.parse"])
            }
        }

        @Test func `of several issues an open one decides, and none is no issue`() {
            #expect(Fallback.Standing(among: [.foreign("a/b#1"), .closed("a/b#2"), .open("a/b#3")]) == .open("a/b#3"))
            #expect(Fallback.Standing(among: [.foreign("a/b#1"), .closed("a/b#2")]) == .closed("a/b#2"))
            #expect(Fallback.Standing(among: []) == .unnamed)
        }

        @Test func `an issue that could not be read stands before a closed one, and one without a name last`() {
            #expect(Fallback.Standing(among: [.closed("a/b#1"), .unread("a/b#2")]) == .unread("a/b#2"))
            #expect(Fallback.Standing(among: [.unnamed, .foreign("a/b#1")]) == .foreign("a/b#1"))
        }

        @Test func `a standing says what holds the fork`() {
            #expect(
                [Fallback.Standing.open("a/b#1"), .unread("a/b#1"), .closed("a/b#1"), .foreign("a/b#1"), .unnamed].map(\.message) == [
                    "not finished until a/b#1 is closed", "not finished, and the state of a/b#1 could not be read", "the fallback names a/b#1, which is no open issue",
                    "the fallback names a/b#1, which is in no package of rule.codes", "the fallback names no issue as owner/name#number or its URL",
                ]
            )
        }
    }
#endif
