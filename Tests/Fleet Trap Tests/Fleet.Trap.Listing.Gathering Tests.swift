#if Command
    import Fleet
    import Fleet_Reason
    import Path
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Listing.Gathering Tests` {
        typealias Trap = Fleet.Trap
        typealias Main = `Fleet.Trap Tests`

        static func gathering(_ modules: Trap.Module...) -> Trap.Listing.Gathering {
            modules.reduce(into: .init()) { $0.gather($1) }
        }

        static func texts(_ modules: Trap.Module...) -> [Trap.File: Trap.Text] {
            modules.reduce(into: [:]) { texts, module in
                for file in module.files { texts[.init(package: module.package, path: file.path)] = .init(file.text) }
            }
        }

        static func call(_ body: (inout Trap.Found) -> Void) -> Trap.Found {
            var call = Trap.Found(kind: .call, start: 0, end: 0, reason: "", passed: false)
            body(&call)
            return call
        }

        @Test func `a value of the callee is the caller's value handed on, and none where the caller tested it`() {
            let gathering = Trap.Listing.Gathering()
            let call = Self.call {
                $0.receiver = "box"
                $0.given = [["i"], ["a", "b"], nil]
                $0.tested = ["box.n"]
            }
            func mapped(_ root: Swift.String) -> Swift.Set<Swift.String>? { gathering.mapped([root], call, ["x", "y", "z"]) }
            #expect(mapped("x") == ["i"])
            #expect(mapped("x.count") == ["i.count"])
            #expect(mapped("y") == ["a", "b"])
            #expect(mapped("z") == nil)
            #expect(mapped("w") == nil)
            #expect(mapped("self.m") == ["box.m"])
            #expect(mapped("self.nn") == ["box.nn"])
            #expect(mapped("self.n") == nil)
            #expect(mapped("self.n.count") == nil)
            #expect(mapped("self") == nil)
            #expect(gathering.mapped(["self.m"], Self.call { _ in }, []) == nil)
        }

        @Test func `a function asks at most sixteen things of its caller by name`() throws {
            for (count, known) in [(16, true), (17, false)] {
                let parameters = (1...count).map { "_ a\($0): Int" }.joined(separator: ", ")
                let checks = (1...count).map { "precondition(a\($0) > 0)" }.joined(separator: "; ")
                let gathering = Self.gathering(try Main.module("public func all(\(parameters)) { \(checks) }"))
                #expect(gathering.bodies.map { $0.summary.needs?.count } == [known ? count : nil])
            }
        }

        @Test func `a setter and an observer of a value anyone can set are entered from outside`() throws {
            let split = try Main.split(
                """
                public struct D { public var n: Int { didSet { _ = UInt(oldValue) } }; public init() { n = 0 } }
                public struct E { var n: Int { didSet { _ = UInt( oldValue) } }; public init() { n = 0 } }
                """
            )
            #expect(split.findings == ["conversion UInt(oldValue)"])
            #expect(split.undecided == ["conversion UInt( oldValue)"])
        }

        @Test func `a body the compiler gives no place stands at the start of its file`() throws {
            let tree = try Trap.Node.read(#"{"_kind": "source_file", "items": [{"_kind": "func_decl", "usr": "s:1t1fyyF", "body": {"_kind": "brace_stmt"}}]}"#)
            let gathering = Self.gathering(.init(name: "t", package: "t", own: true, files: [(path: "t.swift", tree: tree, text: "")]))
            #expect(gathering.bodies.map { [$0.start, $0.end] } == [[0, 0]])
        }

        @Test func `what a macro wrote is told at the start of what it was written for`() throws {
            let module = try Main.module(`Fleet.Trap.Listing.Ground Tests`.macros)
            var gathering = Self.gathering(module)
            let written = try #require(gathering.bodies.numbers.first { gathering.bodies[$0].expanded })
            let own = try #require(gathering.bodies.numbers.first { !gathering.bodies[$0].expanded && gathering.bodies[$0].name == "own" })
            for number in [written, own] {
                gathering.bodies[number].found = [Trap.Found(kind: .fatal, start: 3, end: 9, reason: "", passed: false, expanded: true)]
            }
            let record = Trap.Listing.Record(gathering, texts: Self.texts(module), reasons: [:])
            func position(_ number: Swift.Int) -> [Swift.Int]? {
                gathering.cause(.init(body: number, spot: .init(kind: .fatal, start: 3, end: 9)), record).map { [$0.line, $0.column] }
            }
            #expect(position(written) == [1, 1])
            #expect(position(own) == [4, 1])
            #expect(gathering.cause(.init(body: own, spot: .init(kind: .index, start: 3, end: 9)), record) == nil)
        }

        @Test func `what the tool cannot see traps only where another value fills it`() {
            #expect(!Trap.Found(kind: .unseen, start: 0, end: 0, reason: "", passed: false).traps)
            #expect(Trap.Found(kind: .unseen, start: 0, end: 0, reason: "", passed: false, filled: true).traps)
            #expect(Trap.Found(kind: .index, start: 0, end: 0, reason: "", passed: false).traps)
        }
    }
#endif
