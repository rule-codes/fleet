#if Command
    import Source
    import Source_Identity
    import Fleet
    import Fleet_Reason
    import Path
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Listing.Ground Tests` {
        typealias Trap = Fleet.Trap
        typealias Main = `Fleet.Trap Tests`
        typealias Gathering = `Fleet.Trap.Listing.Gathering Tests`

        static let macros = """
            import Observation
            import Testing
            @Observable final class Kept { var a = 1 }
            func own(_ i: Int) -> Int { Suited().i + i }
            @Suite struct Suited { let i = 1; @Test func one() { #expect([1][0] == 1) } }
            """

        @Test func `what the gathering does not know is nothing, and each module reaches itself`() {
            let ground = Trap.Listing.Ground(.init(), texts: [:], near: ["a": ["a", "b"]])
            #expect(ground.reach(of: "a") == ["a", "b"])
            #expect(ground.reach(of: "c") == ["c"])
            #expect(ground.name(of: "s:none").isEmpty)
            #expect(ground.property("s:none").module.isEmpty)
            #expect(ground.text(of: .init(package: "t", path: "t.swift")).quoted(0, 9).isEmpty)
        }

        @Test func `code a macro wrote rests on its name, and code beside it on its text`() throws {
            func grounds(_ source: Swift.String) throws -> [Swift.Bool: [Swift.UInt64]] {
                let module = try Main.module(source)
                let gathering = Gathering.gathering(module)
                let ground = Trap.Listing.Ground(gathering, texts: Gathering.texts(module), near: gathering.near())
                return Swift.Dictionary(grouping: gathering.bodies.numbers) { gathering.bodies[$0].expanded }.mapValues { $0.map { ground.beside($0, constant: nil).below } }
            }
            let first = try grounds(Self.macros)
            let same = try grounds(Self.macros)
            let other = try grounds(Self.macros.replacing("Suited().i + i", with: "Suited().i - i"))
            #expect(first[true]?.isEmpty == false)
            #expect(first == same)
            #expect(first[true] == other[true])
            #expect(first[false] != other[false])
        }

        static let written = (
            source: "struct Cup {}",
            tree: """
            {"_kind": "source_file", "items": [
            {"_kind": "struct_decl", "usr": "s:1t3CupV", "name": {"base_name": {"name": "Cup"}}, "inherits": {}, "range": {"start": 0, "end": 12}},
            {"_kind": "extension_decl", "extended_type": "$s1t3CupVD", "range": {"buffer_id": "@m", "start": 0, "end": 12},
             "members": [{"_kind": "func_decl", "usr": "s:1t3CupV4sizeyyF", "name": {"base_name": {"name": "size"}}}]},
            {"_kind": "struct_decl", "usr": "s:1t3LidV", "name": {"base_name": {"name": "Lid"}}, "range": {"buffer_id": "@m", "start": 0, "end": 12},
             "members": [{"_kind": "func_decl", "usr": "s:1t3LidV4sizeyyF", "name": {"base_name": {"name": "size"}}}]},
            {"_kind": "func_decl", "usr": "s:1t1fyyF", "name": {"base_name": {"name": "f"}}, "range": {"start": 0, "end": 12}, "body": {"_kind": "brace_stmt", "elements": [
             {"_kind": "declref_expr", "type": "$sSiD", "decl": {"_kind": "decl_ref", "base_name": "size", "decl_usr": "s:1t3CupV4sizeyyF"}},
             {"_kind": "declref_expr", "type": "$sSiD", "decl": {"_kind": "decl_ref", "base_name": "size", "decl_usr": "s:1t3LidV4sizeyyF"}}]}}
            ]}
            """
        )

        @Test func `a type a macro wrote has no text of its own, so what rests on it rests on its name`() throws {
            func beside(_ tree: Swift.String) throws -> Swift.UInt64 {
                let module = Trap.Module(name: "t", package: "t", own: true, files: [(path: "t.swift", tree: try Trap.Node.read(tree), text: Self.written.source)])
                let gathering = Gathering.gathering(module)
                #expect(gathering.shapes.map(\.start) == [0, -1, -1])
                return Trap.Listing.Ground(gathering, texts: Gathering.texts(module), near: gathering.near()).beside(0, constant: nil).below
            }
            let first = try beside(Self.written.tree)
            #expect(try beside(Self.written.tree) == first)
            #expect(try beside(Self.written.tree.replacing("3LidV", with: "3LadV")) != first)
        }

        @Test func `a type that takes a library's default rests on its own member and not on another type's`() throws {
            let source = """
                public struct A: Comparable { public static func < (l: A, r: A) -> Bool { true } }
                public struct B: Comparable { public static func < (l: B, r: B) -> Bool { true }; public static func > (l: B, r: B) -> Bool { false } }
                public enum C: Comparable { case one; public static func < (l: C, r: C) -> Bool { true } }
                public class D: Comparable { public static func < (l: D, r: D) -> Bool { true }; public static func == (l: D, r: D) -> Bool { true } }
                public func a(_ a: A) -> Bool { a > a }
                public func c(_ c: C) -> Bool { c > c }
                public func d(_ d: D) -> Bool { d > d }
                public func any<T: Comparable>(_ t: T) -> Bool { t > t }
                """
            let gathering = Gathering.gathering(try Main.module(source))
            let kinds = Trap.Listing.Kinds(gathering)
            func answers(_ name: Swift.String) throws -> [Swift.String] {
                let body = try #require(gathering.bodies.first { $0.name == name })
                return body.uses.flatMap { kinds.answers(to: $0, in: body) }.filter { gathering.index.declarations[$0]?.name == ">" }
            }
            #expect(try answers("a").isEmpty)
            #expect(try answers("c").isEmpty)
            #expect(try answers("d").count == 1)
            #expect(try answers("any").count == 1)
        }

        static let shared = "package func at(_ a: [Int], _ i: Int) -> Int { a[i] }\npublic func open(_ a: [Int]) -> Int { a[0] }\nfunc near(_ a: [Int], _ i: Int) -> Int { a[ i] }"

        static func listing(_ source: Swift.String, _ reasons: [Fleet.Reason] = [], exposed: Swift.Set<Swift.String> = []) throws -> Trap.Listing {
            var reader = Trap.Listing.Reader()
            reader.add(try Main.module(source))
            return reader.listing(reasons: ["t": reasons], exposed: exposed)
        }

        @Test func `a place that another target's caller can change is partial, also through a value and a caller, and a public or an internal one is not`() throws {
            let source =
                Self.shared
                + "\npackage func fixed() -> Int { [1][3] }\npublic struct Kept { package var n: Int; public func next() -> Int { n + 1 } }\nfunc low(_ a: [Int], _ i: Int) -> Int { a[i ] }\npackage func over(_ a: [Int], _ i: Int) -> Int { low(a, i) }"
            let listing = try Self.listing(source, exposed: ["t"])
            #expect(Swift.Set(listing.all.filter(\.partial).map(\.code)) == ["a[i]", "n + 1", "a[i ]", "[1][3]"])
            #expect(try Self.listing(source, exposed: ["u"]).all.allSatisfy { !$0.partial })
        }

        @Test func `a reason of the whole package counts in a part where only the callers can differ, and nowhere else`() throws {
            let place = try #require(try Self.listing(Self.shared).all.first { $0.code == "a[i]" }?.place)
            let digest = Swift.String("\(place.digest)".prefix(16))
            let whole = Source::Source.Identity(name: place.name, digest: .init("\(digest)-0123456789abcdef"))
            let reasons = try Main.agreed(whole, .safe)
            let part = try Self.listing(Self.shared, reasons, exposed: ["t"])
            #expect(part.harmless.map(\.code) == ["a[i]"])
            #expect(part.harmless.map(\.place) == [whole])
            #expect(part.faults.isEmpty)
            #expect(try Self.listing(Self.shared, reasons).harmless.isEmpty)
            let changed = try Self.listing(Self.shared.replacing("a[i]", with: "a[i] &+ 1"), reasons, exposed: ["t"])
            #expect(changed.harmless.isEmpty)
        }

        @Test func `two places that read the same share a reason, so it counts for neither`() throws {
            let source = "let a = [1]\n_ = a[7]\n_ = a[7]\n"
            let listing = try Self.listing(source)
            let place = try #require(listing.all.first?.place)
            #expect(listing.all.map(\.place) == [place, place])
            let judged = try Self.listing(source, try Main.agreed(place, .safe))
            #expect(judged.harmless.isEmpty)
            #expect(judged.all.count == 2)
            #expect(judged.faults == [place: .shared])
        }

        @Test func `the reasons whose places stay are apart from those left over`() throws {
            let module = try Main.module(Self.shared)
            let record = Trap.Listing.Record(Gathering.gathering(module), texts: Gathering.texts(module), reasons: [:])
            let spots = [3, 4].map { Trap.Spot(kind: .index, start: $0, end: $0) }
            #expect(record.apart(from: [.init(body: 0, spot: spots[0])], [0: .init(spots)]) == [0: [spots[1]]])
        }

        @Test func `a place reached from another module rests on what that module holds`() throws {
            let low = """
                public protocol Row { func at() -> Int }
                package func read(_ row: some Row) -> Int { [1][row.at()] }
                """
            func place(_ value: Swift.Int) throws -> Source::Source.Identity {
                let below = try Main.module(low, named: "low")
                let user = try Main.module("import low\npublic struct Cup: Row { public func at() -> Int { \(value) } }\npublic func f() -> Int { read(Cup()) }", over: low)
                let listing = Trap.Listing.of([.init(name: "low", package: "t", own: true, files: below.files.map { (path: "low.swift", tree: $0.tree, text: $0.text) }), user])
                return try #require(listing.all.first { $0.code == "[1][row.at()]" }?.place)
            }
            #expect(try place(3) == place(3))
            #expect(try place(3) != place(4))
        }

        @Test func `a conformance that an extension states lets the type stand for a generic value`() throws {
            let source = """
                public protocol Row { func at() -> Int }
                public struct A: Row { public func at() -> Int { 1 } }
                public struct B {}
                extension B: Row { public func at() -> Int { 2 } }
                public func any<T: Row>(_ t: T) -> Int { t.at() }
                """
            let gathering = Gathering.gathering(try Main.module(source))
            let body = try #require(gathering.bodies.first { $0.name == "any" })
            let usr = try #require(body.uses.first { gathering.index.declarations[$0]?.requirement == true })
            #expect(Trap.Listing.Kinds(gathering).answers(to: usr, in: body).count == 2)
        }

        @Test func `the digest of a call rests on the places below that no safe reason takes away`() throws {
            let low = "public func a(_ i: Int) -> UInt8 { UInt8(i) }\npublic func b(_ i: Int) -> UInt { UInt(i) }\npublic func both(_ i: Int) -> UInt { b(i) &+ UInt(a(i)) }"
            func reason(_ low: Swift.String, _ claim: Fleet.Reason.Claim) throws -> [Fleet.Reason] {
                let below = try Main.module(low, named: "low")
                let listing = Trap.Listing.of([.init(name: "low", package: "low", own: true, files: below.files)])
                return try Main.agreed(try #require(listing.all.first { $0.code == "UInt8(i)" }?.place), claim)
            }
            func place(_ low: Swift.String, _ reasons: [Fleet.Reason]) throws -> Source::Source.Identity {
                try #require(try Main.stacked(low, "public func f(_ n: Int) -> UInt { both(n) }", reasons: ["low": reasons]).all.first { $0.code == "both(n)" }?.place)
            }
            let bare = try place(low, [])
            let safe = try place(low, try reason(low, .safe))
            #expect(bare != safe)
            #expect(try place(low, try reason(low, .precondition)) == bare)
            let changed = low.replacing("{ UInt8(i) }", with: "{ _ = i; return UInt8(i) }")
            #expect(try place(changed, []) != bare)
            #expect(try place(changed, try reason(changed, .safe)) == safe)
        }

        @Test func `a type is found in the compiler's name of another, whole or without its module, and only as a type`() {
            var lenders = Trap.Listing.Lenders()
            lenders.add(1, name: "Cup", usr: "s:1t3CupV")
            lenders.add(2, name: "Int", usr: "s:Si")
            for _ in 0..<2 { #expect(lenders.shapes(in: "$s1t3CupVD") == [1]) }
            #expect(lenders.shapes(in: "$s1t3BoxVyAA3CupVGD") == [1])
            #expect(lenders.shapes(in: "$sSaySiGD") == [2])
            #expect(lenders.shapes(in: "Si") == [2])
            for type in ["$s1u3CupPD", "$s1u4CupVD", "$s1u3Cu", "$s1u9CupV", "$sx", "3Cup"] { #expect(lenders.shapes(in: type).isEmpty) }
        }

        @Test func `only functions that reach themselves stand in a loop`() throws {
            let gathering = Gathering.gathering(
                try Main.module(
                    "func one(_ i: Int) -> UInt { UInt(i) }\nfunc two(_ i: Int) -> UInt { i > 5 ? two(i &- 9) : UInt(i) }\nfunc three(_ i: Int) -> UInt { i > 5 ? four(i &- 9) : UInt(i) }\nfunc four(_ i: Int) -> UInt { three(i) }"
                )
            )
            let near = gathering.near()
            let loops = Trap.Listing.Loops(gathering, live: gathering.trapping(passed: false, near: near), near: near)
            let looped = gathering.bodies.numbers.filter { loops[$0] != nil }.map { gathering.bodies[$0].name }
            #expect(looped == ["two", "three", "four"])
            #expect(loops.inner.values.map(\.count).sorted() == [1, 1, 1])
        }
    }
#endif
