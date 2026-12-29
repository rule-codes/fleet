#if Command
    import Fleet
    import Fleet_Reason
    import Testing

    @Suite struct `Fleet.Reason Tests` {
        static let place = Fleet.Reason.Place(["A.swift", "", "f"], code: ["a + 1"])

        static func reason(_ place: Fleet.Reason.Place = Self.place) throws -> Fleet.Reason {
            .init(place: place, claim: .safe, text: "bounded", writer: try #require(.init(1)))
        }

        @Test func `a reason counts as soon as it is written`() throws {
            let judged = Fleet.Reason.Judged([try Self.reason()], at: [Self.place])
            #expect(judged.fault(at: Self.place) == nil)
            #expect(judged.said(at: Self.place) == "safe: bounded")
            #expect(judged.summary == "reasons that count: 1; that do not: 0")
        }

        @Test func `a reason whose code changed does not count, and its place says so`() throws {
            let changed = Fleet.Reason.Place(["A.swift", "f"], code: ["a + 2"])
            let judged = Fleet.Reason.Judged([try Self.reason()], at: [changed])
            #expect(changed.name == Self.place.name)
            #expect(judged.reason(at: changed) == nil)
            #expect(judged.fault(at: changed) == .changed)
            #expect(judged.summary == "reasons that count: 0; that do not: 1 (1: its code changed or is gone)")
        }

        @Test func `a reason that does not count for another cause than a change names that cause`() throws {
            let judged = Fleet.Reason.Judged([try Self.reason()], at: [], faults: [Self.place: .shared])
            #expect(judged.fault(at: Self.place) == .shared)
            #expect(judged.summary == "reasons that count: 0; that do not: 1 (1: another place has the same digest)")
        }

        @Test func `a reason speaks of its own place only`() throws {
            let elsewhere = Fleet.Reason.Place(["B.swift", "f"], code: ["a + 1"])
            let twin = Fleet.Reason.Place(["A.swift", "f"], code: ["b + 1"])
            let judged = Fleet.Reason.Judged([try Self.reason()], at: [Self.place, elsewhere, twin])
            #expect(judged.said(at: elsewhere) == "no reason")
            #expect(judged.said(at: twin) == "no reason")
        }

        @Test func `a reason is read with its place, digest, claim, text and writer`() throws {
            let read = try Fleet.Reason.list(
                parsing: #"[{"place": "A.swift f", "digest": "ab", "claim": "lock", "reason": "one lock", "writer": 1}]"#
            )
            let place = Fleet.Reason.Place(name: "A.swift f", digest: "ab")
            #expect(read == [.init(place: place, claim: .lock, text: "one lock", writer: try #require(.init(1)))])
        }

        @Test(arguments: [
            #"{"digest": "ab", "claim": "lock", "reason": "r", "writer": 1}"#,
            #"{"place": "p", "claim": "lock", "reason": "r", "writer": 1}"#,
            #"{"place": "p", "digest": "ab", "claim": "trust me", "reason": "r", "writer": 1}"#,
            #"{"place": "p", "digest": "ab", "claim": "lock", "reason": " ", "writer": 1}"#,
            #"{"place": "p", "digest": "ab", "claim": "lock", "reason": "r"}"#,
            #"{"place": "p", "digest": "ab", "claim": "lock", "reason": "r", "writer": 0}"#,
        ]) func `an entry that misses a part or names no job is refused`(_ entry: Swift.String) {
            #expect(throws: Fleet.Error.self) { try Fleet.Reason.list(parsing: "[\(entry)]") }
        }

        @Test func `reasons that are no JSON, or no list, are refused`() {
            #expect(throws: Fleet.Error.configuration("the reasons are no JSON array")) { try Fleet.Reason.list(parsing: "{}") }
            #expect(throws: Fleet.Error.self) { try Fleet.Reason.list(parsing: "no json") }
        }

        @Test func `two judgements joined count the reasons of both`() throws {
            let other = Fleet.Reason.Place(["B.swift", "g"], code: ["c"])
            let joined = Fleet.Reason.Judged([try Self.reason()], at: [Self.place]).joined(.init([try Self.reason(other)], at: []))
            #expect(joined.reason(at: Self.place) == (try Self.reason()))
            #expect(joined.fault(at: other) == .changed)
            #expect(joined.said(at: other) == "a reason that does not count: its code changed or is gone")
            #expect(joined.summary == "reasons that count: 1; that do not: 1 (1: its code changed or is gone)")
        }

        @Test func `the digest of a place is the first 16 digits of the SHA-256 of its code`() {
            #expect(Fleet.Reason.Place(["A"], code: ["abc"]).digest.description == "ba7816bf8f01cfea")
            #expect(Fleet.Reason.Place(["A"], code: ["a", "b"]).digest != Fleet.Reason.Place(["A"], code: ["ab"]).digest)
        }

        @Test func `each claim belongs to one command`() {
            let all = [
                Fleet.Reason.Claim.traps, Fleet.Reason.Claim.waivers, Fleet.Reason.Claim.breaks, Fleet.Reason.Claim.conformances, Fleet.Reason.Claim.allocations,
            ]
            #expect(all.reduce(0) { $0 + $1.count } == Fleet.Reason.Claim.allCases.count)
            #expect(Swift.Set(all.joined()) == Swift.Set(Fleet.Reason.Claim.allCases))
        }
    }
#endif
