#if Command
    import Source
    import Source_Identity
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

        static func place(_ callee: Swift.String, in caller: Swift.String, _ source: Swift.String, own: Swift.Bool = true) throws -> Source::Source.Identity {
            let module = Trap.Module(name: "t", package: "t", own: own, files: try Main.module(source).files)
            let gathering = Gathering.gathering(module)
            let number = try #require(gathering.bodies.numbers.first { gathering.bodies[$0].name == caller })
            let call = try #require(gathering.bodies[number].calls.first { $0.reason == callee })
            return Trap.Listing.Record(gathering, texts: Gathering.texts(module), reasons: [:]).place(call, in: number)
        }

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
            let place = try Self.place("calm", in: "f", Self.source)
            for claim in [Fleet.Reason.Claim.safe, .precondition] {
                let listing = try Main.own(Self.source, reasons: Main.agreed(place, claim))
                #expect(listing.all.map(\.code) == ["a[0]", "a!"])
                #expect(listing.faults == [place: .needless])
            }
        }

        @Test func `a call whose precondition is not needed puts none on the callers`() throws {
            let source = """
                func calm(_ a: Int) -> Int { a }
                func mid(_ a: Int) -> Int { calm(a) }
                public func top(_ a: Int) -> Int { mid(a) }
                """
            let place = try Self.place("calm", in: "mid", source)
            let listing = try Main.own(source, reasons: Main.agreed(place, .precondition))
            #expect(listing.all.isEmpty)
            #expect(listing.faults == [place: .needless])
        }

        @Test func `a call says whether what it hands over can reach the trap below`() throws {
            let listing = try Main.stacked(
                """
                public func odd(_ k: Int) -> Int { let c = [k].sorted().map { $0 &+ 1 }; return c[0] }
                public func at(_ c: [Int]) -> Int { c[0] }
                """,
                "public func f(_ n: Int) { _ = odd(n); _ = at([n]) }"
            )
            #expect(
                listing.undecided.map { [$0.code, $0.reason] } == [
                    ["odd(n)", "odd holds a trap that no argument is seen to reach"], ["at([n])", "at has a precondition or can trap"],
                ]
            )
        }

        @Test func `the digest of a call that comes back to itself changes with a crash in a package below`() throws {
            let low = "public func low(_ i: Int) { precondition(i != 7) }"
            let user = """
                public func ping(_ i: Int) -> Int { i > 9 ? pong(i &+ 1) : 0 }
                public func pong(_ i: Int) -> Int { low(i); return ping(i) }
                """
            func place(_ low: Swift.String) throws -> Source::Source.Identity {
                let below = try Main.module(low, named: "low")
                let own = try Main.module("import low\n\(user)", over: low)
                let modules = [Trap.Module(name: "low", package: "low", own: false, files: below.files), own]
                let gathering = modules.reduce(into: Trap.Listing.Gathering()) { $0.gather($1) }
                let number = try #require(gathering.bodies.numbers.first { gathering.bodies[$0].name == "ping" })
                let texts = [Trap.File(package: "low", path: below.files[0].path): Trap.Text(low), .init(package: "t", path: own.files[0].path): .init(own.files[0].text)]
                return Trap.Listing.Record(gathering, texts: texts, reasons: [:]).place(try #require(gathering.bodies[number].calls.first), in: number)
            }
            #expect(try place("\(low)\npublic func beside(_ i: Int) -> Int { i }") == place(low))
            #expect(try place(low.replacing("i != 7", with: "i != 8")) != place(low))
        }

        @Test func `a package above sees another crash in the steps of a sequence whose loop comes back to itself`() throws {
            let source = """
                public struct Steps: Sequence, IteratorProtocol { var left: Int
                    public mutating func next() -> Int? { precondition(left != 7); return left > 0 ? walk(left &- 1) : nil } }
                public func walk(_ n: Int) -> Int { for i in Steps(left: n) { return i }; return 0 }
                """
            let place = try Self.place("the iterator", in: "walk", source, own: false)
            #expect(try Self.place("the iterator", in: "walk", "\(source)\npublic func beside(_ i: Int) -> Int { i }", own: false) == place)
            #expect(try Self.place("the iterator", in: "walk", source.replacing("left != 7", with: "left != 8"), own: false) != place)
        }
    }
#endif
