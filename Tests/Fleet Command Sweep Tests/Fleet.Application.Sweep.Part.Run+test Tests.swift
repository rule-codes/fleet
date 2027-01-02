#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Cardinal
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Sweep.Part.Run+test Tests` {
        typealias Tested = Fleet.Application.Stage.Tested

        static let fork = #""owner": "rule-forks""#

        @Test
        func `each way the tests of a repository can end has its own state, reason and attempts`() async throws {
            var part = try Tested()
            try await part.add("passes", ["Passes_Tests.S/a()", "Passes_Tests.S/b()"], chunk: "pass 'Passes_Tests.S/a()' 'Passes_Tests.S/b()'; close; ran 2")
            try await part.add("quiet", ["Quiet_Tests.S/a()", "Quiet_Tests.S/b()"], chunk: "ran 2")
            try await part.add("short", ["Short_Tests.S/a()", "Short_Tests.S/b()"], chunk: "ran 1", alone: "ran 2")
            try await part.add("flaky", ["Flaky_Tests.S/a()"], chunk: "fail 'Flaky_Tests.S/a()'; close; exit 1", alone: "ran 1")
            try await part.add(
                "fails",
                ["Fails_Tests.S/a()", "Fails_Tests.S/b()"],
                head: Self.fork,
                chunk: "pass 'Fails_Tests.S/b()'; fail 'Fails_Tests.S/a()'; close; exit 1",
                alone: "fail 'Fails_Tests.S/a()'; fail 'Fails_Tests.S/b()'; close; exit 1"
            )
            try await part.add("eaten", ["Eaten_Tests.S/a()"], chunk: "exit 1", alone: "echo 'error: Exited with unexpected signal code 9'; exit 1")
            try await part.add("unstarted", ["Unstarted_Tests.S/a()"], chunk: "exit 1", alone: "echo 'error: posix_spawn error: Argument list too long (7)'; exit 1")
            try await part.add("nameless", ["Nameless_Tests.S/a()"], chunk: "exit 3", alone: "for n in $(seq 1 70); do echo \"line $n\"; done; exit 3")
            try await part.add("left", ["Left_Tests.S/a()"])
            let ended = try await part.sweep("--chunk", "1", "--without-tests", "left gone", "--image", "box")
            let results = try part.results()
            #expect(results.count == 9)
            #expect(try part.said("passes") == "green: its tests pass")
            #expect(results["passes"]?.tests == 2 && results["passes"]?.passed == 2)
            #expect(results["passes"]?.attempts?.map(\.kind) == [.passed])
            #expect(try part.said("quiet") == "green: its tests pass (its chunk's run, without a report)")
            #expect(results["quiet"]?.tests == 2 && results["quiet"]?.passed == 2)
            #expect(try part.said("short") == "green: its tests pass")
            #expect(results["short"]?.attempts?.map(\.kind) == [.shared, .passed])
            #expect(results["short"]?.attempts?.first?.detail == "the run it shared with others gave no result for it")
            #expect(results["flaky"]?.unstable == ["Flaky_Tests.S/a()"])
            #expect(results["flaky"]?.attempts?.map(\.kind) == [.failed, .passed])
            #expect(results["flaky"]?.attempts?.first?.detail == "Flaky_Tests.S/a(): no")
            #expect(results["flaky"]?.attempts?.first?.tests == ["Flaky_Tests.S/a()"])
            #expect(try part.said("fails").hasPrefix("red: unstable: Fails_Tests.S/b() failed and passed on the same content\na test fails: failed (2): a(), b()\n"))
            #expect(results["fails"]?.unstable == ["Fails_Tests.S/b()"])
            #expect(results["fails"]?.unpassed?.map(\.test) == ["Fails_Tests.S/a()", "Fails_Tests.S/b()"])
            #expect(results["fails"]?.attempts?.last?.tests == ["Fails_Tests.S/a()", "Fails_Tests.S/b()"])
            #expect(try part.said("eaten") == "notrun: its tests were killed while they ran alone; they may have run out of memory")
            #expect(try part.said("unstarted") == "notrun: the test runner did not start: error: posix_spawn error: Argument list too long (7)")
            #expect(try part.said("nameless") == "red: a test fails: swift test ended with exited(code: 3): no reason was found in its log")
            #expect(try part.said("left") == "excepted: an exception of this platform leaves its tests out")
            let lines = ended.out.split(separator: "\n")
            #expect(lines.contains("listed passes: 2 tests"))
            #expect(lines.contains("nameless: the run names no failure; the end of its log:"))
            #expect(lines.contains("line 70") && lines.contains("line 11") && !lines.contains("line 10"))
            #expect(lines.contains { $0.hasPrefix("listing: exited(code: 0) after ") && $0.hasSuffix(" s") })
            #expect(lines.contains { $0.hasPrefix("chunk 1: 1 repositories, exited(code: 0) after ") && $0.hasSuffix(" s") })
            #expect(lines.contains { $0.hasPrefix("fails alone: exited(code: 1), 0 tests, ") })
            #expect(lines.contains { $0.hasPrefix("flaky alone: exited(code: 0), 1 tests, ") })
            #expect(lines.contains("green passes its tests pass"))
            #expect(try part.calls("swift", containing: "--filter").count == 14)
            #expect(try part.calls("rule", containing: "/fleet/left --without-tests left --build ").count == 1)
            #expect(try part.calls("rule", containing: "--without-tests gone").isEmpty)
            #expect(try part.stage.text("work/toolchain-p.json").contains(#""image":"box""#))
            #expect(try part.stage.text("work/results.jsonl") == part.stage.text("work/results-p.jsonl"))
            #expect(try part.stage.text("work/timing.json") == part.stage.text("work/timing-p.json"))
        }

        @Test
        func `in a fork the tests beside one that ends the process run apart, and each failed one is named`() async throws {
            let tests = ["a", "b", "c", "d"].map { "Trap_Tests.S/\($0)()" }
            let trapping = "echo 'Swift/Array.swift:1: Fatal error: Index out of range'; exit 1"
            let alone = """
                case "$filter" in *S/b*) \(trapping) ;; *S/*) ;; *) \(trapping) ;; esac
                for test in a d; do case "$filter" in *"S/$test"*) pass "Trap_Tests.S/$test()" ;; esac; done
                case "$filter" in *S/c*) fail 'Trap_Tests.S/c()'; close; exit 1 ;; esac
                close
                """
            var part = try Tested()
            try await part.add("trap", tests, head: Self.fork, chunk: trapping, alone: alone)
            _ = try await part.sweep()
            #expect(try part.results()["trap"]?.state == .red)
            #expect(try part.results()["trap"]?.unpassed?.map(\.test) == ["Trap_Tests.S/b()", "Trap_Tests.S/c()"])
        }

        @Test
        func `in a fork a listed test that ends the process is run apart and leaves the repository green`() async throws {
            let trapping = "echo 'Swift/Array.swift:1: Fatal error: Index out of range'; exit 1"
            var part = try Tested()
            try await part.add(
                "listed",
                ["Listed_Tests.S/a()", "Listed_Tests.S/b()"],
                node: #""differences": ["test `Listed_Tests.S.b()`: the original reads what no standard holds."]"#,
                head: Self.fork,
                chunk: trapping,
                alone: "case \"$filter\" in *S/b*) \(trapping) ;; *S/*) ;; *) \(trapping) ;; esac\npass 'Listed_Tests.S/a()'; close"
            )
            _ = try await part.sweep()
            #expect(try part.said("listed") == "green: its tests pass but those census lists as a difference: Listed_Tests.S/b()")
            #expect(try part.results()["listed"]?.tests == 1)
        }

        @Test
        func `a failed test in a nested suite is named, in a run with others and among the tests that run apart`() async throws {
            let tests = ["Nest_Tests.S/Inner/a()", "Nest_Tests.S/Inner/b()"]
            var part = try Tested()
            try await part.add("nest", tests, head: Self.fork, chunk: "exit 1", alone: "fail 'Nest_Tests.S/Inner/a()'; pass 'Nest_Tests.S/Inner/b()'; close; exit 1")
            let trapping = "echo 'Swift/Array.swift:1: Fatal error: Index out of range'; exit 1"
            try await part.add(
                "deep",
                ["Deep_Tests.S/Inner/a()", "Deep_Tests.S/Inner/b()"],
                head: Self.fork,
                chunk: trapping,
                alone: "case \"$filter\" in *Inner*a*) fail 'Deep_Tests.S/Inner/a()'; close; exit 1 ;; *) \(trapping) ;; esac"
            )
            _ = try await part.sweep("--chunk", "1")
            #expect(try part.results()["nest"]?.unpassed?.map(\.test) == ["Nest_Tests.S.Inner/a()"])
            #expect(try part.results()["deep"]?.unpassed?.map(\.test) == ["Deep_Tests.S.Inner/a()", "Deep_Tests.S/Inner/b()"])
        }

        @Test
        func `a test file of the original that does not compile gives way to the fork's, and then is left out`() async throws {
            var part = try Tested()
            let main = Swift.String(repeating: "b", count: 40)
            let tests = "Tests/P Tests"
            try await part.add(
                "sharing",
                ["Sharing_Tests.S/a()"],
                files: ["\(tests)/A.swift": "import Combine\n", "\(tests)/B.swift": "import Combine\n"],
                head: "\(Self.fork), \"main\": \"\(main)\"",
                chunk: "fail 'Sharing_Tests.S/a()'; close; exit 1",
                alone: "fail 'Sharing_Tests.S/a()'; close; exit 1"
            )
            try part.stage.write("ref: refs/heads/main\n", to: "work/forks/sharing/.git/HEAD")
            for file in ["A", "B"] { try part.stage.write("// the fork's \(file)\n", to: "work/forks/sharing/\(tests)/\(file).swift") }
            func round(_ files: Swift.String...) -> Swift.String {
                let errors = files.map { "echo \"$into/packages/sharing/\(tests)/\($0).swift:1:8: error: no such module 'Combine'\" >> \"$into/logs/build-1.log\"" }
                return (errors + ["state sharing red \"its tests do not compile: sharing/\(tests)/\(files[0]).swift:1:8: error: no such module 'Combine'\""]).joined(separator: "\n")
            }
            try part.stage.write(round("A", "B") + "\n", to: "answers/compose-1")
            try part.stage.write(round("B") + "\n", to: "answers/compose-2")
            _ = try await part.sweep()
            #expect(try part.stage.text("work/fleet/sharing/\(tests)/A.swift") == "// the fork's A\n")
            #expect(try part.stage.text("work/fleet/sharing/\(tests)/B.swift").hasPrefix("// rule codes sweep part: "))
            let result = try part.results()["sharing"]
            #expect(result?.unpassed?.map(\.test) == ["Sharing_Tests.S/a()"])
            #expect(result?.detail.hasPrefix("a test fails: failed (1): a()") == true)
            #expect(result?.detail.hasSuffix("where the original's do not compile here: \(tests)/A.swift, \(tests)/B.swift)") == true)
            #expect(try part.stage.exists("work/logs/original-2/build-1.log"))
        }

        @Test
        func `a fork at its own main keeps the error of a test file that does not compile`() async throws {
            var part = try Tested()
            try await part.add("sharing", ["Sharing_Tests.S/a()"], files: ["Tests/P Tests/A.swift": "import Combine\n"], head: Self.fork)
            let error = "sharing/Tests/P Tests/A.swift:1:8: error: no such module 'Combine'"
            try part.stage.write("echo \"$into/packages/\(error)\" > \"$into/logs/build-1.log\"\nstate sharing red \"its tests do not compile: \(error)\"\n", to: "answers/compose")
            _ = try await part.sweep()
            #expect(try part.said("sharing") == "red: its tests do not compile: \(error)")
        }

        @Test
        func `a repository whose tests are not found has the reason its files give`() async throws {
            var part = try Tested()
            try await part.add("bare", manifest: Tested.untested)
            try await part.add("elsewhere", files: ["Tests/P Tests/A.swift": "import Testing\n#if os(Windows)\n    @Test func holds() {}\n#endif\n"])
            try await part.add("lost", files: ["Tests/P Tests/A.swift": "import Testing\n@Test func holds() {}\n"])
            try await part.add("nested", manifest: Tested.untested, files: ["Tests/Package.swift": Tested.tested])
            _ = try await part.sweep()
            #expect(try part.said("bare") == "green: it builds; no test of it was found")
            #expect(try part.results()["bare"]?.untested == "its manifest declares no test target")
            #expect(try part.results()["elsewhere"]?.untested == "each of its test files compiles on another platform only")
            #expect(try part.said("lost").hasPrefix("notrun: it builds, but no test is known to have run"))
            #expect(try part.said("nested").hasPrefix("notrun: it builds, but no test is known to have run"))
        }

        @Test
        func `tests that hang or take too long are stopped, and the test that started last is named`() async throws {
            var silent = try Tested()
            try await silent.add("hangs", ["Hangs_Tests.S/a()"], chunk: "begin 'Hangs_Tests.S/a()'; sleep 36000", alone: "begin 'Hangs_Tests.S/a()'; sleep 36000")
            try await silent.add("still", ["Still_Tests.S/b()"], chunk: "sleep 36000", alone: "sleep 36000")
            _ = try await silent.sweep("--chunk", "1", "--silence", "50")
            let results = try silent.results()
            #expect(try silent.said("hangs") == "red: a test hangs: no output for 50 s after a() started")
            #expect(results["hangs"]?.attempts?.map(\.kind) == [.limit, .limit])
            #expect(results["hangs"]?.attempts?.first?.detail == "a test hangs: no output for 50 s after a() started")
            #expect(results["hangs"]?.attempts?.first?.tests == ["Hangs_Tests.S/a()"])
            #expect(results["hangs"]?.attempts?.last?.detail == "its tests reached a time limit while they ran alone, after a() started")
            #expect(try silent.said("still") == "red: a test hangs: no output for 50 s and no test had started")
            #expect(results["still"]?.attempts?.last?.detail == "its tests reached a time limit while they ran alone")
        }

        @Test
        func `the test that hangs is named by the events of its process, not by a log that was cut short`() async throws {
            var part = try Tested()
            let hang = "begin 'Cut_Tests.S/b()' > /dev/null; echo \"Test Case 'S.testLast' started\"; sleep 36000"
            try await part.add("cut", ["Cut_Tests.S/b()", "Cut_Tests.S/testLast"], chunk: hang, alone: hang)
            _ = try await part.sweep("--silence", "20")
            #expect(try part.said("cut") == "red: a test hangs: no output for 20 s after b() started")
            #expect(try part.results()["cut"]?.attempts?.first?.tests == ["Cut_Tests.S/b()"])
        }

        @Test
        func `tests that write on and on are stopped at their time limit`() async throws {
            var part = try Tested()
            try await part.add("slow", ["Slow_Tests.S/a()"], chunk: "while true; do echo x; sleep 1; done", alone: "while true; do echo x; sleep 1; done")
            _ = try await part.sweep("--chunk-timeout", "3", "--test-timeout", "4", "--single-deadline", "0")
            #expect(try part.said("slow") == "red: a test fails: its tests did not end within 4 s")
            #expect(try part.results()["slow"]?.attempts?.map(\.kind) == [.shared, .limit])
        }

        @Test(arguments: [("--silence", "/bin/sleep 3600", "wrote no output for 20 s"), ("--list-timeout", "while true; do echo x; sleep 1; done", "did not end within 20 s")])
        func `a listing that hangs or takes too long leaves every repository without a result`(option: Swift.String, list: Swift.String, reason: Swift.String) async throws {
            var part = try Tested()
            try await part.add("a", ["A_Tests.S/a()"])
            try part.stage.write(list, to: "answers/list")
            _ = try await part.sweep(option, "20")
            #expect(try part.said("a") == "notrun: listing the tests \(reason)")
        }

        @Test
        func `of repositories in one run only those with a failure run alone, and a folder in the log names one`() async throws {
            var part = try Tested()
            try await part.add("alpha", ["Alpha_Tests.S/a()"], alone: "ran 1")
            try await part.add("beta", ["Beta_Tests.S/b()"], alone: "ran 1")
            try await part.add("gamma", ["Gamma_Tests.S/c()", "Gamma_Tests.S/d()"], alone: "ran 2")
            try part.stage.write(
                "pass 'Alpha_Tests.S/a()'; fail 'Beta_Tests.S/b()'; begin 'Gamma_Tests.S/c()'; close\necho \"$TMPDIR/work/fleet/gamma/Sources/G.swift:1:1: Fatal error: x\"; exit 1\n",
                to: "answers/Alpha"
            )
            _ = try await part.sweep()
            let results = try part.results()
            #expect(results["alpha"]?.attempts?.map(\.kind) == [.passed])
            #expect(results["alpha"]?.tests == 1)
            #expect(results["beta"]?.unstable == ["Beta_Tests.S/b()"])
            #expect(results["gamma"]?.attempts?.map(\.kind) == [.failed, .passed])
            #expect(results["gamma"]?.attempts?.first?.detail.hasSuffix("Fatal error: x") == true)
        }

        @Test
        func `a repository of which a failed run shows only some tests runs alone too`() async throws {
            var part = try Tested()
            try await part.add("alpha", ["Alpha_Tests.S/a()", "Alpha_Tests.S/b()"], alone: "ran 2")
            try await part.add("beta", ["Beta_Tests.S/c()"], alone: "ran 1")
            try part.stage.write("pass 'Alpha_Tests.S/a()'; fail 'Beta_Tests.S/c()'; close; exit 1\n", to: "answers/Alpha")
            _ = try await part.sweep()
            #expect(try part.results()["alpha"]?.attempts?.map(\.kind) == [.shared, .passed])
        }

        @Test
        func `tests too many for one filter run in two, and their logs and counts are taken together`() async throws {
            var part = try Tested()
            let long = Swift.String(repeating: "x", count: 100)
            let tests = ["S", "T"].flatMap { suite in (0..<350).map { "Big_Tests.\(suite)/\(long)\($0)()" } }
            try await part.add("big", tests, chunk: "ran 350")
            _ = try await part.sweep()
            #expect(try part.said("big") == "green: its tests pass (its chunk's run, without a report)")
            #expect(try part.results()["big"]?.tests == 700)
            #expect(try part.calls("swift", containing: "/events-1-2.jsonl").count == 1)
            #expect(try part.stage.exists("work/logs/test-chunk-1-2.log"))
            var failing = try Tested()
            try await failing.add("big", tests, chunk: "case \"$events\" in *-2.jsonl) ran 350 ;; *) exit 1 ;; esac", alone: "echo 'it crashed'; exit 1")
            _ = try await failing.sweep()
            #expect(try failing.said("big") == "red: a test fails: it crashed")
            #expect(try failing.calls("swift", containing: "--filter").count == 4)
        }

        @Test
        func `on macOS a repository for Linux alone is offplatform`() async throws {
            var part = try Tested()
            try await part.add("a", node: #""platforms": "linux""#)
            _ = try await part.sweep(platform: "macos")
            #expect(try part.said("a") == "offplatform: its inventory row names platforms linux, not apple")
        }

        @Test
        func `repositories that share a suite each run their own product, and a forwarded case is named as in its package`() async throws {
            var part = try Tested()
            try await part.add(
                "alpha",
                manifest: "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"p\", targets: [.testTarget(name: \"PTests\")])\n",
                files: ["Tests/PTests/BoxTests.swift": "import XCTest\nfinal class BoxTests: XCTestCase {\n    func testA() {}\n}\n"],
                head: Self.fork,
                runner: "echo 'Shared/Suite/x()'"
            )
            try await part.add("beta", ["Beta_Tests.S/a()"], runner: "echo 'Shared/Suite/x()'; echo 'no test'")
            try await part.add("gamma", ["Gamma_Tests.S/a()"], chunk: "pass 'Gamma_Tests.S/a()'; close; ran 1", runner: "exit 3")
            part.listed += ["alpha_composed.BoxTests/testA", "Shared/Suite/x()"]
            let failing = """
                echo "Test Case 'BoxTests.testA' started at 1"; echo "/w/B.swift:1: error: BoxTests.testA : no"
                echo "Test Case 'BoxTests.testA' failed (0.1 seconds)"; exit 1

                """
            for file in ["product-alpha", "product-alpha-alone"] { try part.stage.write(failing, to: "answers/\(file)") }
            try part.stage.write("pass 'Beta_Tests.S/a()' 'Shared/Suite/x()'; close; ran 2\n", to: "answers/product-beta")
            let ended = try await part.sweep()
            let results = try part.results()
            #expect(try part.said("gamma") == "green: its tests pass")
            #expect(results["beta"]?.tests == 2)
            #expect(results["alpha"]?.state == .red)
            #expect(results["alpha"]?.unpassed?.map(\.test) == ["PTests.BoxTests/testA"])
            #expect(try part.calls("swift", containing: "--test-product alpha-composed --filter").count == 2)
            #expect(try part.calls("swift", containing: "--test-product beta-composed --filter").count == 1)
            #expect(ended.out.contains("listed alpha: 2 tests\n"))
        }
    }
#endif

#if Command && !os(Windows)
    extension `Fleet.Application.Sweep.Part.Run+test Tests` {
        @Test
        func `a fork whose only failed tests are differences census lists is green, and so is each attempt`() async throws {
            var part = try Tested()
            let failing = "fail 'Listed_Tests.S/a()'; close; echo '✘ Test run with 1 tests in 1 suite failed after 0.1 seconds with 1 issue.'; exit 1"
            try await part.add(
                "listed",
                ["Listed_Tests.S/a()"],
                node: #""differences": ["test `Listed_Tests.S.a()`: the upstream reads what no standard holds."]"#,
                head: Self.fork,
                chunk: failing,
                alone: failing
            )
            _ = try await part.sweep()
            #expect(try part.said("listed") == "green: its tests pass but those census lists as a difference: Listed_Tests.S/a()")
            #expect(try part.results()["listed"]?.attempts?.map(\.kind) == [.passed, .passed])
        }

        @Test
        func `in a fork a test that the runs apart give no result of is named as failed`() async throws {
            var part = try Tested()
            let trapping = "echo 'Swift/Array.swift:1: Fatal error: Index out of range'; exit 1"
            try await part.add(
                "lost",
                ["Lost_Tests.S/a()", "Lost_Tests.S/e()"],
                head: Self.fork,
                chunk: trapping,
                alone: "case \"$filter\" in *S/*) ;; *) \(trapping) ;; esac\ncase \"$filter\" in *S/a*) pass 'Lost_Tests.S/a()' ;; esac\nclose"
            )
            _ = try await part.sweep()
            let found = try part.results()["lost"]
            #expect(found?.unpassed == [.init(test: "Lost_Tests.S/e()", outcome: .failed, reason: "it gave no result")], "\(found.map { "\($0)" } ?? "")")
        }

        @Test
        func `a test file of the original stays where the logs name none, or the fork's files cannot be fetched`() async throws {
            var part = try Tested()
            let main = Swift.String(repeating: "b", count: 40)
            let tests = "Tests/P Tests"
            for (name, module) in [("silent", "Silent_Tests"), ("unfetched", "Unfetched_Tests")] {
                try await part.add(name, ["\(module).S/a()"], files: ["\(tests)/A.swift": "import Combine\n"], head: "\(Self.fork), \"main\": \"\(main)\"")
            }
            try part.stage.write("ref: refs/heads/main\n", to: "work/forks/silent/.git/HEAD")
            try part.stage.write("", to: "work/forks/unfetched")
            try part.stage.write(
                "state silent red 'its tests do not compile: silent/x'\n"
                    + "echo \"$into/packages/unfetched/\(tests)/A.swift:1:8: error: no such module 'Combine'\" >> \"$into/logs/build-1.log\"\n"
                    + "state unfetched red 'its tests do not compile: unfetched/x'\n",
                to: "answers/compose-1"
            )
            let ended = try await part.sweep()
            #expect(ended.out.contains("the fork's test files are not at hand: "))
            #expect(try !part.stage.exists("work/logs/original-1"))
            for name in ["silent", "unfetched"] {
                #expect(try part.results()[name]?.state == .red, "\(name)")
                #expect(try part.stage.text("work/fleet/\(name)/\(tests)/A.swift") == "import Combine\n", "\(name)")
            }
        }
    }
#endif
