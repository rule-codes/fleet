#if Command
    import Git
    import JSON
    import Fleet
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Broken Tests` {
        typealias Broken = Fleet.Sweep.Broken

        static func id(_ digit: Swift.Character) throws -> Git.Object.ID { try #require(Git.Object.ID(rawValue: Swift.String(repeating: digit, count: 40))) }

        static func broken(_ state: Sweep.State?, at: Swift.Int = 100) throws -> Broken {
            let sha = try id("a")
            return .init(
                code: "code",
                judge: "judge",
                at: at,
                check: state.map { .init(name: "kit", owner: "stack", sha: sha, state: $0, detail: "said") },
                lines: [.object([("state", "place")])],
                verdicts: [.object([("break", "a")])]
            )
        }

        @Test func `a package is measured again for its own code or the check, and for no other commit`() throws {
            let red = try Self.broken(.red)
            let (here, later) = (try Self.id("a"), try Self.id("b"))
            #expect(red.standing(code: "code", judge: "judge", sha: here, measurement: nil, now: 100) == .held)
            #expect(red.standing(code: "code", judge: "judge", sha: later, measurement: nil, now: 100) == .moved)
            let other = Sweep.Measurement(content: "b", beneath: [:], outside: [:], compiler: "any", machine: "any", check: "judge")
            #expect(red.standing(code: "code", judge: "judge", sha: here, measurement: other, now: 100) == .moved)
            #expect(red.standing(code: "other", judge: "judge", sha: here, measurement: nil, now: 100) == .owed)
            #expect(red.standing(code: "code", judge: "other", sha: here, measurement: nil, now: 100) == .owed)
        }

        @Test func `a package half judged is owed, and one that could not be measured is tried again after a week`() throws {
            let sha = try Self.id("a")
            #expect(try Self.broken(nil).standing(code: "code", judge: "judge", sha: sha, measurement: nil, now: 100) == .owed)
            #expect(try Self.broken(.notrun).standing(code: "code", judge: "judge", sha: sha, measurement: nil, now: 99 + Broken.again) == .held)
            #expect(try Self.broken(.notrun).standing(code: "code", judge: "judge", sha: sha, measurement: nil, now: 100 + Broken.again) == .retried)
        }

        @Test func `a result moved to another commit keeps its state and its places`() throws {
            let later = try Self.id("b")
            let moved = try Self.broken(.red).moved(to: later, measurement: nil)
            #expect(moved.check?.sha == later)
            #expect(moved.check?.state == .red)
            #expect(moved.lines.count == 1)
        }

        @Test func `what is kept reads back as it was written`() throws {
            for state in [Sweep.State.red, nil] {
                let kept = try Self.broken(state)
                let read = try Broken(json: kept.json)
                #expect(try read.json.serialize() == kept.json.serialize())
                #expect(read.check == kept.check)
            }
        }
    }
#endif
