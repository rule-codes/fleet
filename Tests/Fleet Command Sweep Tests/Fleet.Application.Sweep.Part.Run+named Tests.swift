#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Cardinal
    import JSON
    import Process
    import Fleet
    import Fleet_Sweep
    import Sweep
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Sweep.Part.Run+named Tests` {
        typealias Part = Fleet.Application.Sweep.Part

        typealias Run = Fleet.Application.Sweep.Part.Run

        static let chunk = [(name: "alpha", modules: ["Alpha_Tests", "Shared"]), (name: "beta", modules: ["Beta_Tests"])]

        @Test
        func `a path below the fleet or the composed packages is named from the repository on`() {
            #expect(Part.shortened("error: /w/fleet/a/A.swift:1") == "error: a/A.swift:1")
            #expect(Part.shortened("x:/w/packages/a/A.swift") == "x:a/A.swift")
            #expect(Part.shortened("/w/fleet/a/A.swift") == "a/A.swift")
            #expect(Part.shortened("w/fleet/a and /w/packages/b/B.swift") == "w/fleet/a and b/B.swift")
            #expect(Part.shortened("at /fleet/a/A.swift") == "at a/A.swift")
            #expect(Part.shortened("nothing") == "nothing")
        }

        @Test
        func `the test that started last is read from XCTest's lines and from Swift Testing's`() {
            #expect(Run.started(in: "Test Case 'A.a' started at 1\nTest Case 'A.b' started at 2\nx\n") == "A.b")
            #expect(Run.started(in: "◇ Test a() started.\n◇ Suite S started.\n◇ Test Suite x started.\n") == "a()")
            #expect(Run.started(in: "' started Test Case '\n") == nil)
            #expect(Run.started(in: "' started Test Case 'A.a' started\n") == "A.a")
            #expect(Run.started(in: " started. Test x\n") == nil)
            #expect(Run.started(in: "Test Case 'x' passed\n") == nil)
        }

        @Test
        func `a test belongs to the one repository that lists it, under the name it is listed by`() {
            let listed = ["Alpha_Tests.S/a()", "Beta_Tests.S/a()", "Beta_Tests.S/b()", "Alpha_Tests.Box/testC", "Shared.S/d()", "Alpha_Tests.S/d()"]
            #expect(Run.place(of: "b()", among: Self.chunk, listed: listed).map { "\($0.name) \($0.test)" } == "beta Beta_Tests.S/b()")
            #expect(Run.place(of: "a()", among: Self.chunk, listed: listed) == nil)
            #expect(Run.place(of: "-[Alpha_Tests.Box testC]", among: Self.chunk, listed: listed).map { "\($0.name) \($0.test)" } == "alpha Alpha_Tests.Box/testC")
            #expect(Run.place(of: "Box.testC", among: Self.chunk, listed: listed).map(\.name) == "alpha")
            #expect(Run.place(of: "d()", among: Self.chunk, listed: listed).map { "\($0.name) \($0.test)" } == "alpha d()")
            #expect(Run.place(of: "gone()", among: Self.chunk, listed: listed) == nil)
        }

        @Test
        func `a failure names a repository by its folder, or by a test file only it has`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("", to: "alpha/Tests/A/One.swift")
            try stage.write("", to: "beta/Tests/B/Two.swift")
            try stage.write("", to: "gamma/Package.swift")
            func named(_ lines: Swift.Substring...) throws -> Swift.Set<Swift.String> { try Run.named(by: lines, among: ["alpha", "beta", "gamma", "delta"], fleet: stage.root) }
            #expect(try named("/w/fleet/alpha/A.swift:1: error: x", "/w/packages/gamma/G.swift", "/w/fleet/other/O.swift", "/w/fleet//x") == ["alpha", "gamma"])
            #expect(try named("✘ Test b() recorded an issue at Two.swift:3:4") == ["beta"])
            #expect(try named("✘ Test b() failed at Sources/Two.swift:3:4", "ended at noon") == [])
            #expect(try named("✘ x at Three.swift:3:4") == [])
        }

        @Test
        func `a trap is told of the one repository its line names, or of the only test that ran`() throws {
            let listed = ["Alpha_Tests.S/a()", "Beta_Tests.S/c()"]
            let both = "◇ Test a() started.\n◇ Test c() started.\n/w/fleet/beta/B.swift:1: Fatal error: x\n"
            let told = try Run.told(by: both, among: Self.chunk, listed: listed, fleet: "/w/fleet")
            #expect(told.keys.sorted() == ["beta"])
            #expect(told["beta"]?.tests == ["Beta_Tests.S/c()"])
            #expect(try Run.told(by: "✘ Test gone() recorded an issue at A.swift:1:1: no\n", among: Self.chunk, listed: listed, fleet: "/w/fleet").isEmpty)
            let twice = try Run.told(
                by: "✘ Test a() recorded an issue at A.swift:1:1: no\n✘ Test b() recorded an issue at A.swift:2:1: not\n",
                among: Self.chunk,
                listed: ["Alpha_Tests.S/a()", "Alpha_Tests.S/b()"],
                fleet: "/w/fleet"
            )
            #expect(twice["alpha"]?.tests == ["Alpha_Tests.S/a()", "Alpha_Tests.S/b()"])
            #expect(twice["alpha"]?.detail.contains("no") == true)
        }

        @Test
        func `a kill just before the limit is the limit's, and one well before it is memory's`() {
            #expect(Run.attempt((.signaled(signal: 9), ""), reports: [], seconds: 95, limit: 100).kind == .limit)
            #expect(Run.attempt((.signaled(signal: 9), ""), reports: [], seconds: 94, limit: 100).kind == .memory)
            #expect(Run.attempt((.signaled(signal: 9), ""), reports: [], seconds: .max, limit: .max).kind == .limit)
            #expect(Run.attempt((.exited(code: 1), "x: Fatal error: gone\n"), reports: [], seconds: 1, limit: 9).detail == "x: Fatal error: gone")
        }

        @Test
        func `a list of tests is one filter up to its limit, and one byte more divides it`() {
            let listed = ["A_Tests.S/a()", "A_Tests.T/b()", "B_Tests.S/c()"]
            #expect(Run.filters(["A_Tests", "B_Tests"], listed: listed, limit: 42) == [#"^(A_Tests\.|B_Tests\.)"#])
            #expect(Run.filters(["A_Tests", "B_Tests"], listed: listed, limit: 41) == [#"^(A_Tests\.)"#, #"^(B_Tests\.)"#])
            #expect(Run.filters(["A_Tests"], listed: listed, limit: 28) == [#"^(A_Tests\.)"#])
            #expect(Run.filters(["A_Tests"], listed: listed, limit: 27) == [#"^(A_Tests[./]S(/|$))"#, #"^(A_Tests[./]T(/|$))"#])
            #expect(Run.filters(["A_Tests", "C_Tests"], listed: listed, limit: 27) == [#"^(A_Tests[./]S(/|$))"#, #"^(A_Tests[./]T(/|$)|C_Tests\.)"#])
            #expect(Run.filters(["C_Tests"], listed: listed, limit: 0) == [#"^(C_Tests\.)"#])
        }

        @Test
        func `a chunk below one repository is one, and the largest is no more than there are`() {
            let map = [(name: "a", modules: ["A"]), (name: "b", modules: ["B"]), (name: "c", modules: ["C"])]
            func sizes(_ chunk: Swift.Int) -> [Swift.Int] { Run.groups(map, listed: [], runners: [:], chunk: chunk).map(\.entries.count) }
            #expect(sizes(0) == [1, 1, 1] && sizes(-5) == [1, 1, 1])
            #expect(sizes(2) == [2, 1])
            #expect(sizes(3) == [3] && sizes(.max) == [3])
        }

        @Test
        func `an outage is read from the text without a verdict, from the first verdict, or from the one that was killed`() throws {
            let killed = try JSON.parse(#"{"name":"b","state":"notrun","detail":"x\nthe build was killed; it may have run out of memory"}"#)
            #expect(Run.outage((.exited(code: 0), "a\nerror: No space left on device\n"), verdicts: [])?.detail == "error: No space left on device")
            #expect(Run.outage((.exited(code: 1), "No space left on device"), verdicts: [try JSON.parse(#"{"state":"green"}"#)]) == nil)
            #expect(Run.outage((.exited(code: 1), ""), verdicts: [try JSON.parse(#"{"state":"green"}"#), killed])?.detail == "the build was killed; it may have run out of memory")
            #expect(Run.outage((.signaled(signal: 9), "No space left on device"), verdicts: []) == nil)
        }

        @Test
        func `an outage of the machine goes before one of the network that was written first`() {
            let both = Run.outage((.exited(code: 2), "Failed to clone x\nNo space left on device\n"), verdicts: [])
            #expect(both?.kind == .machine && both?.detail == "No space left on device")
            #expect(Run.outage((.exited(code: 2), "Failed to clone x\n"), verdicts: [])?.detail == "Failed to clone x")
        }

        @Test
        func `the program that composes is the one stated, or else the one that runs`() {
            #expect(Run.program("/b/rule", running: ["/a/rule", "codes"]) == "/b/rule")
            #expect(Run.program("", running: ["/a/rule", "codes"]) == "/a/rule")
            #expect(Run.program("", running: []) == "rule")
        }

        @Test
        func `a suite too long for one filter is divided by the slashes outside its quotes`() {
            let nested = ["A.Box/T/`a/b`()", "A.Box/T/`c`()", "A.Box/U/d()"]
            #expect(
                Run.filters(["A.Box.T", "A.Box.U"], listed: nested, limit: 29)
                    == [#"^(A[./]Box/T/`a/b`\(\)(/|$))"#, #"^(A[./]Box/T/`c`\(\)(/|$)|A[./]Box[./]U/)"#]
            )
            #expect(Run.filters(["A"], listed: ["A.`x/y`/a()", "A.z()"], limit: 13) == [#"^(A[./]`x/y`(/|$))"#, #"^(A[./]z\(\)(/|$))"#])
            #expect(Run.filters(["A"], listed: nested, limit: 31) == [#"^(A[./]Box/T/`a/b`\(\)(/|$)|A[./]Box/T/`c`\(\)(/|$))"#, #"^(A[./]Box/U/d\(\)(/|$))"#])
            #expect(Run.filters(["B"], listed: ["B.free()", "B.other()"], limit: 10) == [#"^(B[./]free\(\)(/|$))"#, #"^(B[./]other\(\)(/|$))"#])
        }

        @Test
        func `a repository in no runner's list runs its product with the tests listed for it`() {
            let map = [(name: "a", modules: ["S"]), (name: "b", modules: ["S.T"])]
            let groups = Run.groups(map, listed: ["S.x()"], runners: ["b": ["S.T/y()"]], chunk: 5)
            #expect(groups.map(\.listed) == [["S.x()"], ["S.T/y()"]])
        }

        @Test
        func `a line of declared tests without modules names none`() throws {
            #expect(try Run.declared([JSON.parse(#"{"name":"a"}"#)], among: ["A"]) == ["A": []])
        }

        @Test
        func `a module without a compile time is refused`() throws {
            let line = try JSON.parse(#"{"name":"a","modules":[{"module":"A"}]}"#)
            #expect(throws: Fleet.Error.self) { try Run.measures([line], of: ["a"], at: ["a": .init(sha: Swift.String(repeating: "a", count: 40))]) }
        }

        @Test
        func `the last line of a build is that of its newest log, and a folder without one has none`() throws {
            let stage = try Fleet.Application.Stage()
            #expect(Run.lastBuildLine(in: "\(stage.root)/gone") == nil)
            try stage.write("x\n", to: "logs/other.log")
            #expect(Run.lastBuildLine(in: "\(stage.root)/logs") == nil)
            try stage.write("\n", to: "logs/build-1.log")
            #expect(Run.lastBuildLine(in: "\(stage.root)/logs") == nil)
            try stage.write("no number\n", to: "logs/build-x.log")
            try stage.write("one\n", to: "logs/build-2.log")
            #expect(Run.lastBuildLine(in: "\(stage.root)/logs") == "build-2.log: one")
            try Fleet.Application.Compose.make("\(stage.root)/logs/build-10.log")
            #expect(Run.lastBuildLine(in: "\(stage.root)/logs") == nil)
        }
    }
#endif
