#if Command
    import Fleet
    import Fleet_Reason
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Listing.Judge Tests` {
        typealias Trap = Fleet.Trap
        typealias Main = `Fleet.Trap Tests`
        typealias Gathering = `Fleet.Trap.Listing.Gathering Tests`

        static let source = """
            func at(_ i: Int) -> UInt { UInt(i) }
            func calm(_ i: Int) -> Int { i }
            public func f(_ n: Int) { _ = at(n); _ = calm(n) }
            """

        static func judge(unread: Swift.Bool = false, trapping: Swift.Bool = true) throws -> (verdict: (Trap.Found) -> Trap.Verdict?, calls: [Trap.Found]) {
            var gathering = Gathering.gathering(try Main.module(source))
            if unread { for number in gathering.bodies.numbers { gathering.bodies[number].source = nil } }
            let traps = trapping ? gathering.trapping(passed: false) : .init(absent: false)
            let calls = gathering.bodies.first { $0.name == "f" }?.calls ?? []
            let judge = Trap.Listing.Judge(gathering, traps: traps, shown: gathering.shown())
            func verdict(_ call: Trap.Found) -> Trap.Verdict? {
                var judge = judge
                return judge.verdict(on: call)
            }
            return (verdict, calls)
        }

        @Test func `a call is judged by the values it hands over, and one that shows none has no way in`() throws {
            let (verdict, calls) = try Self.judge()
            var at = try #require(calls.first { $0.reason == "at" })
            #expect(verdict(at)?.safe == false)
            #expect(verdict(at)?.ways == [["n"]])
            at.shown = nil
            #expect(verdict(at)?.ways == [])
            at.callees = ["s:none"]
            #expect(verdict(at) == nil)
        }

        @Test func `a body that cannot trap is safe, and one no longer read is judged by what it shows`() throws {
            let (verdict, calls) = try Self.judge(unread: true)
            let at = try #require(calls.first { $0.reason == "at" })
            #expect(verdict(at)?.safe == false)
            #expect(verdict(at)?.ways == [["n"]])
            #expect(try Self.judge(trapping: false).verdict(at)?.safe == true)
        }

        @Test func `a call inside the callee that names two bodies, one or a cleared one is judged each in its own way`() throws {
            let low = """
                public protocol Row { func at(_ i: Int) -> UInt }
                public struct A: Row { public init() {}; public func at(_ i: Int) -> UInt { UInt(i) } }
                public struct B: Row { public init() {}; public func at(_ i: Int) -> UInt { UInt(i &+ 1) } }
                public func through(_ row: any Row, _ i: Int) -> UInt { row.at(i) }
                public func small(_ i: Int) -> UInt8 { UInt8(i) }
                public func both(_ i: Int, _ k: Int) -> UInt { UInt(small(i)) &+ A().at(k) }
                """
            let user = "public func f(_ n: Int) { _ = both(n, 1); _ = both(1, 2) }\npublic func g(_ n: Int) { _ = both(1, n) }\npublic func h(_ n: Int) { _ = through(A(), n) }"
            let split = try Main.across(low, user)
            #expect(split.findings == ["both(n, 1)", "both(1, n)"])
            #expect(split.undecided == ["through(A(), n)"])
            let below = try Main.module(low, named: "low")
            let place = try #require(Trap.Listing.of([.init(name: "low", package: "low", own: true, files: below.files)]).all.first { $0.code == "UInt8(i)" }?.place)
            let listing = try Main.stacked(low, user, reasons: ["low": try Main.agreed(place, .safe)])
            #expect(listing.all.map(\.code) == ["both(1, n)", "through(A(), n)"])
        }

        @Test func `a call that comes back with the same values adds nothing of its own`() throws {
            let low = """
                func walk(_ i: Int, _ again: Bool) -> UInt { again ? walk(i, again) : UInt(i) }
                public func fixed(_ again: Bool) -> UInt { walk(3, again) }
                public func handed(_ n: Int) -> UInt { walk(n, true) }
                """
            let split = try Main.across(low, "public func f(_ b: Bool) { _ = fixed(b) }\npublic func g(_ n: Int) { _ = handed(n) }")
            #expect(split.findings == ["handed(n)"])
            #expect(split.undecided.isEmpty)
        }

        @Test func `two calls that come back through each other are both judged by what they reach`() throws {
            let low = """
                func there(_ i: Int, _ again: Bool) -> UInt { again ? back(i, again) : 0 }
                func back(_ i: Int, _ again: Bool) -> UInt { again ? there(i, again) : UInt(i) }
                public func first(_ n: Int, _ again: Bool) -> UInt { there(n, again) }
                public func second(_ n: Int, _ again: Bool) -> UInt { back(n, again) }
                """
            let split = try Main.across(low, "public func f(_ n: Int, _ b: Bool) { _ = first(n, b) }\npublic func g(_ n: Int, _ b: Bool) { _ = second(n, b) }")
            #expect(split.findings == ["first(n, b)", "second(n, b)"])
        }

        @Test func `what is safe only as long as a call that comes back is safe is not remembered as safe`() throws {
            let two = """
                func there(_ i: Int, _ again: Bool) -> UInt { again ? back(i, again) : UInt(i) }
                func back(_ i: Int, _ again: Bool) -> UInt { again ? there(i, again) : 0 }
                public func first(_ n: Int, _ again: Bool) -> UInt { there(n, again) }
                public func second(_ n: Int, _ again: Bool) -> UInt { back(n, again) }
                """
            let user = "public func f(_ n: Int, _ b: Bool) { _ = first(n, b) }\npublic func g(_ n: Int, _ b: Bool) { _ = second(n, b) }"
            let split = try Main.across(two, user)
            #expect(split.findings == ["first(n, b)", "second(n, b)"], "\(split)")
            let three = """
                func one(_ i: Int, _ again: Bool) -> UInt { again ? two(i, again) : UInt(i) }
                func two(_ i: Int, _ again: Bool) -> UInt { again ? three(i, again) : 0 }
                func three(_ i: Int, _ again: Bool) -> UInt { again ? one(i, again) : 1 }
                public func first(_ n: Int, _ again: Bool) -> UInt { one(n, again) }
                public func second(_ n: Int, _ again: Bool) -> UInt { two(n, again) }
                """
            let round = try Main.across(three, user)
            #expect(round.findings == ["first(n, b)", "second(n, b)"], "\(round)")
        }

        @Test func `a function whose every caller keeps a bound is judged with it`() throws {
            let low = """
                func at(_ a: [Int], _ i: Int, _ k: Int) -> UInt { _ = a[i]; return UInt(k) }
                public func f(_ a: [Int], _ i: Int, _ n: Int) -> UInt { i >= 0 && i < a.count ? at(a, i, n) : 0 }
                """
            let split = try Main.across(low, "public func g(_ a: [Int], _ i: Int) { _ = f(a, i, 3) }\npublic func h(_ a: [Int], _ n: Int) { _ = f(a, 3, n) }")
            #expect(split.findings == ["f(a, 3, n)"])
            #expect(split.undecided.isEmpty)
        }

        @Test func `a call names only the places below that its own values reach`() throws {
            let low = """
                public protocol Row { func at(_ i: Int) -> UInt }
                public struct A: Row { public init() {}; public func at(_ i: Int) -> UInt { UInt(i) } }
                public struct B: Row { public init() {}; public func at(_ i: Int) -> UInt { UInt(i &+ 1) } }
                public func both(_ i: Int, _ k: Int) -> UInt { UInt(UInt8(i)) &+ UInt(k) }
                public func outer(_ i: Int, _ k: Int) -> UInt { both(i, k) }
                public func mixed(_ row: any Row, _ i: Int, _ k: Int) -> UInt { UInt(UInt8(i)) &+ row.at(k) }
                """
            func lines(_ call: Swift.String) throws -> [Swift.Int] {
                let listing = try Main.stacked(low, "public func f(_ n: Int) -> UInt { \(call) }")
                return try #require(listing.all.first { $0.code == call }?.causes).map(\.line).sorted()
            }
            #expect(try lines("both(1, n)") == [4])
            #expect(try lines("outer(1, n)") == [4])
            #expect(try lines("mixed(A(), 1, n)") == [2, 3])
            #expect(try lines("mixed(A(), n, 1)") == [2, 3, 6])
        }

        @Test func `many calls in one function are each judged, however many came before`() throws {
            let low = "public func small(_ i: Int) -> UInt8 { UInt8(i) }"
            let calls = (0..<60).map { "_ = small(\($0))" }.joined(separator: "; ")
            #expect(try Main.across(low, "public func f() { \(calls) }").findings.isEmpty)
            #expect(try Main.across(low, "public func f() { \(calls); _ = small(300) }").findings + Main.across(low, "public func f() { \(calls) }").undecided == ["small(300)"])
        }

        @Test func `a method is judged with what its type keeps true of itself`() throws {
            let low = Main.scanner + "extension Scan { public func rest(_ k: Int) -> UInt { _ = source[offset...]; return UInt(k) } }"
            let split = try Main.across(low, "public func f(_ s: Scan) { _ = s.rest(3) }\npublic func g(_ s: Scan, _ n: Int) { _ = s.rest(n) }")
            #expect(split.findings == ["s.rest(n)"])
            #expect(split.undecided.isEmpty)
        }
    }
#endif
