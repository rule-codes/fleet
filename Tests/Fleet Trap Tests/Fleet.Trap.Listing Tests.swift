#if Command
    import Fleet
    import Fleet_Reason
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Listing Tests` {
        typealias Trap = Fleet.Trap
        typealias Main = `Fleet.Trap Tests`
        typealias Gathering = `Fleet.Trap.Listing.Gathering Tests`

        static let source = """
            func low(_ a: [Int]) -> Int { a[0] }
            func calm(_ a: Int) -> Int { a }
            public func f(_ a: [Int]) -> Int { calm(low(a)) }
            public func g(_ a: Int?) -> Int { a! }
            """

        @Test func `a listing that is filtered keeps only the places asked for, and what it says of the reasons`() throws {
            let place = try #require(try Main.own(Self.source).places.first?.place)
            for claim in [Fleet.Reason.Claim.safe, .precondition] {
                let listing = try Main.own(Self.source, reasons: Main.agreed(place, claim))
                let some = listing.filtered { $0.line == 1 }
                #expect(some.all.map(\.code) == ["a[0]"])
                #expect(some.faults == listing.faults)
                #expect(some.below == listing.below)
                #expect(listing.filtered { _ in false }.all.isEmpty)
            }
        }

        @Test func `a file without its text has no place`() throws {
            let module = try Main.module(Self.source)
            let gathering = Gathering.gathering(module)
            #expect(Trap.Listing(gathering, texts: Gathering.texts(module), reasons: [:]).all.count == 2)
            #expect(Trap.Listing(gathering, texts: [:], reasons: [:]).all.isEmpty)
        }

        @Test func `a reason for a call that cannot trap is not needed, whatever it claims`() throws {
            let module = try Main.module(Self.source)
            let gathering = Gathering.gathering(module)
            let number = try #require(gathering.bodies.numbers.first { gathering.bodies[$0].name == "f" })
            let call = try #require(gathering.bodies[number].calls.first { $0.reason == "calm" })
            let place = Trap.Listing.Record(gathering, texts: Gathering.texts(module), reasons: [:]).place(call, in: number)
            for claim in [Fleet.Reason.Claim.safe, .precondition] {
                let listing = try Main.own(Self.source, reasons: Main.agreed(place, claim))
                #expect(listing.all.map(\.code) == ["a[0]", "a!"])
                #expect(listing.faults == [place: .needless])
            }
        }
    }
#endif
