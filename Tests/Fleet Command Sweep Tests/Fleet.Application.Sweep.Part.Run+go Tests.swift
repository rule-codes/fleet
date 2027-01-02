#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Cardinal
    import JSON
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Sweep.Part.Run+go Tests` {
        typealias Tested = Fleet.Application.Stage.Tested

        static let passing = "pass 'A_Tests.S/a()'; close; ran 1"

        @Test
        func `a repository that cannot be fetched, read or put in release form is not run, nor is what depends on it`() async throws {
            var part = try Tested()
            part.state("unfetched", sha: "")
            try await part.add("above", node: #""deps": ["unfetched"]"#)
            try await part.add("higher", node: #""deps": ["above"]"#)
            try await part.add("closed")
            part.heads[3] = part.heads[3].replacing("}", with: #", "unreadable": true}"#)
            part.state("unformed", sha: Swift.String(repeating: "b", count: 40))
            try part.stage.write("", to: "work/fleet/unformed/.git/empty")
            try part.stage.write(Tested.tested, to: "work/fleet/unformed/Package.swift")
            try await part.add("a", ["A_Tests.S/a()"], node: #""deps": ["closed"]"#, chunk: Self.passing)
            let ended = try await part.sweep()
            #expect(try part.said("unfetched") == "notrun: its checkout could not be fetched at the sweep's head")
            #expect(try part.results()["unfetched"]?.attempts?.map(\.kind) == Swift.Array(repeating: .network, count: 4))
            #expect(try part.said("above") == "notbuilt: it depends on unfetched: its checkout could not be fetched")
            #expect(try part.said("higher") == "notbuilt: it depends on unfetched: its checkout could not be fetched")
            #expect(try part.said("closed") == "notrun: it takes a repository this runner cannot read")
            #expect(try part.results()["closed"]?.attempts?.map(\.kind) == [.failed])
            #expect(try part.said("unformed") == "notrun: its release form could not be derived")
            #expect(try part.said("a") == "green: its tests pass")
            #expect(ended.out.contains("fetch failed: unfetched: "))
            #expect(ended.out.contains("release form failed: unformed: "))
            #expect(ended.out.contains("notbuilt above it depends on unfetched"))
            let composed = try part.calls("rule")
            #expect(composed.count == 1)
            #expect(composed.first?.hasPrefix("rule codes compose \(part.stage.root)/work/fleet/a --build --platform linux --configuration debug --rounds 16 --weigh --into ") == true)
            let mirrors = try JSON.parse(part.stage.text("work/mirrors.json"))
            #expect(Swift.Set((mirrors["object"].array ?? []).map { Swift.String($0["mirror"]) }) == ["\(part.stage.root)/work/fleet/a"])
        }

        @Test
        func `a build that the machine fails runs again, twice at most, and each run is an attempt`() async throws {
            let full = "echo 'round 1: 2'; echo hidden; echo 'x: 1 repositories build'; for name in $names; do state $name notrun 'cannot write: No space left on device'; done; exit 1\n"
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            for number in 1...2 { try part.stage.write(full, to: "answers/compose-\(number)") }
            let ended = try await part.sweep()
            #expect(try part.said("a") == "green: its tests pass")
            #expect(try part.results()["a"]?.attempts?.map(\.kind) == [.machine, .machine, .passed])
            #expect(ended.out.contains("the build failed by the machine, not by a package; it runs again: cannot write: No space left on device\n"))
            #expect(ended.out.contains("build: yes after 0 builds, "))
            var never = try Tested()
            try await never.add("a", ["A_Tests.S/a()"])
            try never.stage.write(full, to: "answers/compose")
            let last = try await never.sweep()
            #expect(try never.said("a") == "notrun: cannot write: No space left on device")
            #expect(try never.results()["a"]?.attempts?.map(\.kind) == [.machine, .machine, .machine])
            #expect(try never.calls("rule").count == 3)
            #expect(last.out.contains("round 1: 2\nx: 1 repositories build\n"))
            #expect(!last.out.contains("hidden"))
            #expect(last.out.contains("build: no after 0 builds, "))
        }

        @Test
        func `a build of one repository that memory ends runs with two compilers and then with one`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"])
            try part.stage.write("state a notrun 'the build was killed (round 1); it may have run out of memory'; exit 1\n", to: "answers/compose")
            _ = try await part.sweep()
            let calls = try part.calls("rule")
            #expect(calls.map { $0.hasSuffix(" --jobs 2") } == [false, true, false])
            #expect(calls.last?.hasSuffix(" --jobs 1") == true)
        }

        @Test
        func `what compose says of each repository is its result, and its options are those of the part`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try await part.add("untests", ["Untests_Tests.S/a()"])
            for name in ["broken", "refused", "waiting", "below"] { try await part.add(name) }
            try part.stage.write(
                """
                state a green; state untests red 'its tests do not compile: x'; state broken red 'its sources do not compile: /w/fleet/broken/A.swift:1'
                state refused notrun 'its manifest is refused: x'; state waiting notrun 'nothing'; state below notbuilt 'it depends on broken'
                printf '{"name":"a","detail":"the compiler crashed on x"}\\n' > "$into/crashes.jsonl"
                printf '{"name":"a","modules":[{"module":"A","milliseconds":12}]}\\n' > "$into/compile.jsonl"
                for n in 1 2; do echo x > "$into/logs/build-$n.log"; done; echo x > "$into/logs/other.log"; echo x > "$into/logs/build-3.txt"

                """,
                to: "answers/compose"
            )
            let ended = try await part.sweep("--configuration", "release", "--rounds", "7", "--default-traits", "--without-traits", "a gone")
            #expect(try part.results()["a"]?.attempts?.map(\.kind) == [.crashed, .passed])
            #expect(try part.said("untests") == "red: its tests do not compile: x")
            #expect(try part.said("broken") == "red: its sources do not compile: broken/A.swift:1")
            #expect(try part.said("refused") == "notrun: its manifest is refused: x")
            #expect(try part.said("waiting") == "notrun: nothing")
            #expect(try part.said("below") == "notbuilt: it depends on broken")
            let call = try #require(try part.calls("rule").first)
            #expect(call.contains(" --without-traits a --default-traits --build --platform linux --configuration release --rounds 7 "))
            #expect(!call.contains("gone"))
            #expect(try part.calls("swift", containing: "test --skip-build -c release -Xswiftc -enable-testing --list-tests").count == 1)
            #expect(ended.out.contains("build: yes after 2 builds, ") && ended.out.contains("\ntests: "))
            let timing = try JSON.parse(part.stage.text("work/timing-p.json"))
            #expect(Swift.Int(timing["rounds"]) == 2)
            #expect(try part.stage.text("work/measures-p.jsonl").contains(#""measures":[{"suite":"A","metric":"compile","value":12}]"#))
        }

        @Test
        func `a repository built apart takes along what built, and leaves out the tests that did not compile`() async throws {
            var part = try Tested()
            for name in ["untests", "refused", "below"] { try await part.add(name) }
            try await part.add("apart", ["Apart_Tests.S/a()"], node: #""deps": ["untests", "refused", "below"]"#, chunk: "pass 'Apart_Tests.S/a()'; close; ran 1")
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try part.stage.write(
                """
                state a green; state untests red 'its tests do not compile: x'; state refused notrun 'its manifest is refused: x'
                state below notbuilt 'it depends on x'; state apart notrun 'it cannot stand in one graph with the packages beside it: x'

                """,
                to: "answers/compose-1"
            )
            _ = try await part.sweep()
            #expect(try part.said("apart") == "green: its tests pass")
            let calls = try part.calls("rule")
            #expect(calls.count == 2)
            #expect(calls.last?.contains("/fleet/untests --without-tests untests ") == true)
            #expect(calls.last?.contains("/fleet/refused") == false && calls.last?.contains("/fleet/below") == false)
        }

        @Test
        func `a refused manifest is the result of its own repository, and the others are not built again without it`() async throws {
            var part = try Tested()
            for name in ["a", "b"] { try await part.add(name) }
            try part.stage.write("state a notrun 'its manifest is refused: x'; state b notrun 'nothing'; exit 1\n", to: "answers/compose")
            _ = try await part.sweep()
            #expect(try part.said("a") == "notrun: its manifest is refused: x" && part.said("b") == "notrun: nothing")
            #expect(try part.calls("rule").count == 1)
        }

        @Test
        func `a build reads no result that an earlier one left`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try part.stage.write(#"{"name":"a","state":"red","detail":"old"}"# + "\n", to: "work/composed/results.jsonl")
            _ = try await part.sweep()
            #expect(try part.said("a") == "green: its tests pass")
        }

        @Test
        func `each result is measured with the versions of the build it comes from`() async throws {
            func resolved(_ digit: Swift.String) -> Swift.String {
                let pin = #"{"location":"https://github.com/swiftlang/swift-syntax","state":{"revision":"\#(Swift.String(repeating: digit, count: 40))"}}"#
                return "echo '{\"pins\":[\(pin)]}' > \"$into/Package.resolved\"; "
            }
            var part = try Tested()
            for name in ["a", "b"] { try await part.add(name, node: #""outside": ["swiftlang/swift-syntax"]"#) }
            try part.stage.write(
                resolved("1") + "state a red 'its sources do not compile: x'; state b notrun 'it cannot stand in one graph with the packages beside it: x'; exit 1\n",
                to: "answers/compose-1"
            )
            try part.stage.write(resolved("2") + "state b red 'its sources do not compile: x'; exit 1\n", to: "answers/compose")
            _ = try await part.sweep()
            let measured = try ["a", "b"].map { try #require(try part.results()[$0]?.measurement).outside }
            #expect(measured[0] != measured[1])
        }

        @Test
        func `with a minute left no run is shared, and each repository's tests run alone`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing, alone: "ran 1")
            _ = try await part.go(deadline: 60, least: 1)
            #expect(try part.results()["a"]?.attempts?.map(\.kind) == [.shared, .passed])
            #expect(try part.calls("swift", containing: "--filter").count == 1)
        }

        @Test
        func `a result compose does not know stops the part, and every repository says so`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"])
            try part.stage.write("state a purple\n", to: "answers/compose")
            let ended = try await part.sweep(exit: 2)
            #expect(try part.said("a") == "notrun: the part stopped: \(Fleet.Error.configuration("rule codes compose gave a a state no result has: purple"))")
            #expect(ended.err.hasPrefix("rule codes sweep part: "))
        }

        @Test
        func `a build that ends without a verdict or writes nothing says what it wrote last`() async throws {
            var failed = try Tested()
            try await failed.add("a", ["A_Tests.S/a()"])
            try failed.stage.write("echo 'error: no such option'; echo usage; exit 64\n", to: "answers/compose")
            _ = try await failed.sweep()
            #expect(try failed.said("a") == "notrun: rule codes compose failed: error: no such option")
            var silent = try Tested()
            try await silent.add("a", ["A_Tests.S/a()"])
            try silent.stage.write(
                "echo old > \"$into/logs/build-9.log\"; printf 'first\\n/w/fleet/a/A.swift: last\\n  \\n' > \"$into/logs/build-10.log\"; sleep 36000\n",
                to: "answers/compose"
            )
            _ = try await silent.sweep("--silence", "50")
            #expect(try silent.said("a") == "notrun: the build wrote no output for 50 s: build-10.log: a/A.swift: last")
        }

        @Test
        func `a build that does not end says that its own time or the part's ran out`() async throws {
            let brief = "#!/bin/sh\nexec /bin/sleep 0.01\n"
            var own = try Tested(sleep: brief)
            try await own.add("a", ["A_Tests.S/a()"])
            try own.stage.write("/bin/sleep 3600\n", to: "answers/compose")
            _ = try await own.go(deadline: 100, least: 1)
            let owned = try own.said("a")
            #expect(owned.hasPrefix("notrun: the build did not end before the part's deadline: rule: time limit of "), "\(owned)")
            var again = try Tested(sleep: brief)
            try await again.add("a", ["A_Tests.S/a()"])
            try again.stage.write("state a notrun 'No space left on device'; exit 1\n", to: "answers/compose-1")
            try again.stage.write("/bin/sleep 3600\n", to: "answers/compose")
            _ = try await again.go(deadline: 100, least: 1)
            let ended = try again.said("a")
            #expect(ended.hasPrefix("notrun: the part's time ran out before its build ended: rule: time limit of "), "\(ended)")
        }

        @Test
        func `a build that writes nothing and has no log says that it wrote nothing`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"])
            try part.stage.write("/bin/sleep 3600\n", to: "answers/compose")
            _ = try await part.sweep("--silence", "20")
            #expect(try part.said("a") == "notrun: the build wrote no output for 20 s: rule: no output for 20 s")
        }

        @Test
        func `a part without the time for a build, or for its halves after one, says so`() async throws {
            var none = try Tested()
            try await none.add("a", ["A_Tests.S/a()"])
            _ = try await none.go(deadline: 100, least: 200)
            #expect(try none.said("a") == "notrun: the part's time ran out before its build could start")
            #expect(try none.calls("rule").isEmpty)
            var halves = try Tested()
            for name in ["a", "b"] { try await halves.add(name) }
            try halves.stage.write("echo 6 > \"$TMPDIR/spent\"; for name in $names; do state $name notrun 'nothing'; done\n", to: "answers/compose")
            _ = try await halves.go(deadline: 100, least: 94)
            #expect(try halves.said("a") == "notrun: nothing" && halves.said("b") == "notrun: nothing")
            #expect(try halves.calls("rule").count == 1)
        }

        @Test
        func `a member that is only built is given no result, and one the heads do not name could not be fetched`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try await part.add("built")
            part.members.append("unnamed")
            part.state("lost", sha: "")
            _ = try await part.sweep(tested: ["a", "unnamed"])
            #expect(try part.results().keys.sorted() == ["a", "unnamed"])
            #expect(try part.said("unnamed") == "notrun: its checkout could not be fetched at the sweep's head")
            #expect(try part.calls("rule", containing: "/fleet/built --without-tests built ").count == 1)
        }

        @Test
        func `a compiler's crash and a platform of others have results of their own`() async throws {
            var part = try Tested()
            try await part.add("a")
            try await part.add("b", node: #""platforms": "ios,macos""#)
            try part.stage.write("state a red 'the compiler crashed on a/A.swift: x'; state b green\n", to: "answers/compose")
            _ = try await part.sweep()
            #expect(try part.results()["a"]?.attempts?.map(\.kind) == [.crashed])
            #expect(try part.said("b") == "offplatform: its inventory row names platforms ios,macos, not linux")
        }

        @Test
        func `a folder is moved where it is one, and one that cannot be moved is an error`() throws {
            typealias Run = Fleet.Application.Sweep.Part.Run
            let stage = try Fleet.Application.Stage()
            try stage.write("x", to: "logs/a")
            try Run.move("\(stage.root)/gone", to: "\(stage.root)/before")
            #expect(try !stage.exists("before"))
            #expect(throws: Fleet.Error.self) { try Run.move("\(stage.root)/logs", to: "\(stage.root)/no/folder/before") }
            try Run.move("\(stage.root)/logs", to: "\(stage.root)/before")
            #expect(try stage.text("before/a") == "x" && !stage.exists("logs"))
        }

        @Test
        func `a part divided into halves adds up its times and measures, and builds each in a folder of its own`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try await part.add("b", ["B_Tests.S/a()"], chunk: "pass 'B_Tests.S/a()'; close; ran 1")
            let half = """
                for name in $names; do
                    state $name green; printf '{"name":"%s","modules":[{"module":"M","milliseconds":1}]}\\n' $name > "$into/compile.jsonl"
                done
                echo x > "$into/logs/build-1.log"

                """
            try part.stage.write("for name in $names; do state $name notrun 'the build was killed (round 1); it may have run out of memory'; done; exit 1\n", to: "answers/compose-1")
            try part.stage.write(half, to: "answers/compose")
            try part.stage.write("of the part before", to: "work/logs/3/before/build-1.log")
            let ended = try await part.sweep()
            #expect(try part.said("a") == "green: its tests pass" && part.said("b") == "green: its tests pass")
            #expect(ended.out.contains("the part is divided: the build was killed (round 1); it may have run out of memory\n"))
            #expect(ended.out.contains("build 2 of the part: 1 repositories tested, 1 members\n"))
            #expect(ended.out.contains("build 3 of the part: 1 repositories tested, 1 members\n"))
            #expect(try Swift.Int(JSON.parse(part.stage.text("work/timing-p.json"))["rounds"]) == 2)
            #expect(try part.stage.text("work/measures-p.jsonl").split(separator: "\n").count == 2)
            #expect(try part.stage.text("work/logs/3/before/build-1.log") == "x\n")
            #expect(try part.stage.exists("work/logs/2/compose.log") && part.stage.exists("work/logs/3/list.txt"))
        }

        @Test
        func `each build of a traced part keeps its trace, a lost one's too, and no trace changes a result`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try await part.add("b", ["B_Tests.S/a()"], chunk: "pass 'B_Tests.S/a()'; close; ran 1")
            let step = #"printf '[\n{"dur":3,"name":"x","ph":"X","ts":1}' > "$into/traces/trace-1.events""#
            try part.stage.write(
                """
                mkdir -p "$into/traces"; \(step)
                for name in $names; do state $name notrun 'cannot write: No space left on device'; done; exit 1

                """,
                to: "answers/compose-1"
            )
            try part.stage.write(
                """
                \(step); printf '\\n]\\n' >> "$into/traces/trace-1.events"; echo broken > "$into/traces/trace-10.events"; : > "$into/traces/trace-2.events"
                for name in $names; do state $name notrun 'the build was killed (round 1); it may have run out of memory'; done; exit 1

                """,
                to: "answers/compose-2"
            )
            let ended = try await part.sweep("--trace")
            #expect(try part.said("a") == "green: its tests pass" && part.said("b") == "green: its tests pass")
            #expect(try part.calls("rule").allSatisfy { $0.contains(" --trace") })
            let read = """
                {"trace":"trace-1-1.events","state":"cut","steps":1}
                {"trace":"trace-2-1.events","state":"complete","steps":1}
                {"trace":"trace-2-2.events","state":"unmeasured","detail":"the build wrote no trace"}
                {"trace":"trace-2-10.events","state":"unmeasured","detail":"the trace does not begin as one"}

                """
            #expect(try part.stage.text("work/logs/traces.jsonl") == read)
            #expect(ended.out.contains("traces:\n" + read))
            #expect(try part.stage.exists("work/logs/trace-1-1.events"))
            #expect(try part.stage.text("work/logs/2/traces.jsonl") == #"{"trace":"","state":"unmeasured","detail":"no build of the part left a trace"}"# + "\n")
        }

        @Test
        func `a part measured on a list resolves the packages the list names, and keeps each result by its key`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try part.lay()
            let sha = try #require(try Fleet.Application.Sweep.heads("\(part.stage.root)/work/heads.json")["a"]?.sha)
            try part.stage.write(
                """
                [{"name": "rule-codes/a", "sha": "\(sha)", "role": "row"},
                 {"name": "swiftlang/swift-syntax", "sha": "\(Swift.String(repeating: "c", count: 40))", "role": "package", "version": "604.0.0"}]
                """,
                to: "work/list.json"
            )
            _ = try await part.sweep()
            #expect(try part.stage.text("work/composed/Package.resolved").contains("swift-syntax"))
            #expect(try part.stage.text("work/keyed-linux--p.jsonl").contains("\(sha)"))
        }

        @Test
        func `a part whose time is spent does not run a repository's tests alone`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"])
            try part.stage.write("cat \"$TMPDIR/listed\"; echo 5 > \"$TMPDIR/spent\"\n", to: "answers/list")
            _ = try await part.go(deadline: 5, least: 1)
            #expect(try part.said("a") == "notrun: the part's time ran out before its tests ran alone")
            #expect(try part.calls("swift", containing: "--filter").isEmpty)
        }

        @Test
        func `a test that hung until the part's time was spent is red without a run alone`() async throws {
            var part = try Tested(sleep: "")
            try await part.add("a", ["A_Tests.S/a()"], chunk: "begin 'A_Tests.S/a()'; echo 100 > \"$TMPDIR/spent\"; sleep 3600")
            _ = try await part.go(deadline: 100, least: 1, silence: 10)
            #expect(try part.said("a").hasPrefix("red: a test hangs: no output for 10 s after a() started"))
            #expect(try part.calls("swift", containing: "--filter").count == 1)
        }

        @Test
        func `a repository to be built apart has the reason when no time is left for it`() async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"], chunk: Self.passing)
            try await part.add("b", ["B_Tests.S/a()"])
            try part.stage.write("echo 2 > \"$TMPDIR/spent\"; state a green; state b notrun 'it cannot stand in one graph with the packages beside it: x'\n", to: "answers/compose")
            _ = try await part.go(deadline: 302, least: 300)
            #expect(try part.said("a") == "green: its tests pass")
            #expect(try part.said("b") == "notrun: it cannot stand in one graph with the packages beside it, and the part's time ran out before it was built apart")
            #expect(try part.stage.exists("work/timing-p.json"))
        }

        @Test
        func `a part that is not in the plan and a configuration that is none are refused`() async throws {
            var part = try Tested()
            try await part.add("a")
            #expect(try await part.sweep("--configuration", "fast", exit: 2).err.contains("--configuration is debug or release, not fast"))
            for deadline in ["0", "-9223372036854775808"] {
                #expect(try await part.sweep("--deadline=\(deadline)", exit: 2).err.contains("--deadline is at least 1 second, not \(deadline)"))
            }
            #expect(try await part.stage.run("sweep", "part", "q", "--work", "\(part.stage.root)/work", exit: 2).err.contains("plan.json has no part q"))
        }

        #if os(Linux)
            @Test
            func `with an image the command runs again inside it, and one no program can be given is refused`() async throws {
                var part = try Tested()
                try await part.add("a")
                try part.stage.tool("docker", "case \"$1\" in image) echo 'box@sha256:1' ;; run) exit 7 ;; esac")
                _ = try await part.sweep("--container", "box", "--seccomp", "/s.json", exit: 7)
                let call = try #require(try part.stage.calls.first { $0.hasPrefix("docker run ") })
                #expect(call.hasPrefix("docker run --rm --security-opt seccomp=/s.json ") && call.contains(" --memory ") && call.contains(" box bash -ec "))
                let long = Swift.String(repeating: "x", count: 200_000)
                #expect(try await part.sweep("--container", long, exit: 2).err.hasPrefix("rule codes sweep part: "))
            }
        #endif
    }
#endif
