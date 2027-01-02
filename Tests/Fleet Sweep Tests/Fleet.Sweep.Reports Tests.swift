#if Command
    import Cardinal
    import Git
    import Fleet
    import Fleet_Composition
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Sweep

    @Suite(.instance) struct `Fleet.Sweep.Reports Tests` {
        let sha = Git.Object.ID(rawValue: "000000000000000000000000000000000000000a")!

        @Test func `the coverage line takes the package line's state and counts`() {
            let output = """
                {"target":"A","function":"f()","file":"Sources/A/A.swift","line":3,"count":0,"state":"never executed"}
                {"package":"A","state":"red","functions":40,"executed":37,"never executed":3,"absent":0,"lines":200,"lines executed":180,"tests passed":true}
                """
            let line = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "")
            #expect(line.state == .red)
            #expect(line.detail == "3 of 40 functions never ran; 180 of 200 lines ran")
            let empty = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 0, output: #"{"package":"A","state":"empty","functions":0}"#, error: "")
            #expect(empty.state == .empty)
            #expect(empty.detail == "no public function")
            let excepted = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 0, output: #"{"package":"A","state":"excepted","functions":0}"#, error: "")
            #expect(excepted.state == .excepted)
        }

        @Test func `a package that does not build gives notrun, never a blank state`() {
            let output = """
                {"package":"A","state":"notbuilt","functions":0,"executed":0,"never executed":0,"absent":0,"lines":0,"lines executed":0}
                """
            let line = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "notbuilt: A depends on b, which does not compile\n")
            #expect(line.state == .notrun)
            #expect(line.detail == "notbuilt: A depends on b, which does not compile")
        }

        @Test func `a build that fails gives notrun with the first compile error, never red with no function`() {
            let output = #"{"package":"A","state":"red","functions":0,"executed":0,"never executed":0,"lines":0,"lines executed":0,"tests passed":false}"#
            let error = "the tests gave no coverage record (swift test ended with 1)\n/w/A.swift:3:9: error: cannot find 'x' in scope\n/w/A.swift:4:9: error: second\n"
            let line = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: error)
            #expect(line.state == .notrun)
            #expect(line.detail == "/w/A.swift:3:9: error: cannot find 'x' in scope")
        }

        @Test func `a run that fails is named by what ended it, never by the notice of a target that is no library`() {
            let notice = Fleet.Sweep.Reports.outside("B Macros")
            #expect(notice == "rule codes coverage: B Macros is not measured: it is no library target")
            let failed = Fleet.Sweep.Reports.coverage(
                name: "a",
                owner: "stack",
                sha: sha,
                status: 2,
                output: "",
                error: "\(notice)\nrule codes coverage: swift package describe ended with 1\n"
            )
            #expect(failed.state == .notrun)
            #expect(failed.detail == "rule codes coverage: swift package describe ended with 1")
            let silent = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 2, output: "", error: "\(notice)\n")
            #expect(silent.detail == "rule codes coverage --json ended with 2")
            let output = #"{"package":"A","state":"red","functions":0,"executed":0,"never executed":0,"lines":0,"lines executed":0,"tests passed":false}"#
            let untested = Fleet.Sweep.Reports.coverage(
                name: "a",
                owner: "stack",
                sha: sha,
                status: 1,
                output: output,
                error: "\(notice)\nthe tests gave no coverage record (swift test ended with 1)\n"
            )
            #expect(untested.detail == "the tests gave no coverage record (swift test ended with 1)")
        }

        @Test func `failing tests of a package that builds keep their count`() {
            let output = #"{"package":"A","state":"red","functions":4,"executed":4,"never executed":0,"lines":20,"lines executed":20,"tests passed":false}"#
            let line = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "")
            #expect(line.state == .red)
            #expect(line.detail == "the tests failed; 0 of 4 functions never ran; 20 of 20 lines ran")
        }

        @Test(arguments: [
            (
                "✘ Test \"a cursor ends\" recorded an issue at A.swift:3:9: Expectation failed: 1 == 2\n✘ Test \"a cursor ends\" failed after 0.1 seconds with 1 issue.\n",
                "✘ Test \"a cursor ends\" recorded an issue at A.swift:3:9: Expectation failed: 1 == 2"
            ),
            ("A/A.swift:9: Fatal error: Index out of range\n", "A/A.swift:9: Fatal error: Index out of range"),
            ("error: the runner could not start\n\n", "error: the runner could not start"),
        ])
        func `failing tests are named by the first of them, or by what stopped the run`(log: Swift.String, first: Swift.String) {
            let output = #"{"package":"A","state":"red","functions":18,"executed":18,"never executed":0,"lines":20,"lines executed":20,"tests passed":false}"#
            let line = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "the tests failed (swift test ended with 1)\n" + log)
            #expect(line.state == .red)
            #expect(line.detail == "the tests failed: \(first); 0 of 18 functions never ran; 20 of 20 lines ran")
        }

        @Test func `the standard line has the counts, and each finding while there is room`() {
            func line(_ status: Swift.Int, _ output: Swift.String, _ error: Swift.String = "") -> Sweep::Sweep.Check {
                Fleet.Sweep.Reports.standard(name: "a", owner: "stack", sha: sha, status: status, output: output, error: error)
            }
            let green = line(0, #"{"document":"RFC 1","state":"green","clauses":9,"shown":5,"left out":3,"not done yet":1,"findings":0}"#)
            #expect(green.state == .green)
            #expect(green.detail == "RFC 1: 9 parts, 5 shown, 3 left out, 1 not done yet")
            let total = #"{"document":"RFC 1","state":"red","clauses":9,"shown":5,"left out":2,"not done yet":1,"findings":2}"#
            let red = line(1, #"{"finding":"section 4: shown without code"}"# + "\n" + #"{"finding":"rule row: stated more than once"}"# + "\n" + total)
            #expect(red.state == .red)
            #expect(red.detail == "RFC 1: 9 parts, 5 shown, 2 left out, 1 not done yet: section 4: shown without code; rule row: stated more than once")
            let many = line(1, Swift.String(repeating: #"{"finding":"section 4: shown without code"}"# + "\n", count: 100) + total)
            #expect(many.detail.count < 1000)
            #expect(many.detail.hasSuffix(" more"))
            let unread = line(0, #"{"document":"iso-7","state":"not judged"}"#, "")
            #expect(unread.state == .empty)
            #expect(unread.detail == "the text of the document of iso-7 cannot be read")
            let stopped = line(2, "", "rule codes standard: the tests do not build\n")
            #expect(stopped.state == .notrun)
            #expect(stopped.detail == "rule codes standard: the tests do not build")
        }

        @Test func `the sweep's README check reads the interface read at the same head`() {
            let check = ["rule", "codes", "readme", "--repository", "stack/a", "--check", "--json"]
            #expect(Fleet.Sweep.Reports.readme(rule: "rule", repository: .init(owner: "stack", name: "a"), interface: "/w/a.json") == check + ["--interface", "/w/a.json"])
            #expect(Fleet.Sweep.Reports.readme(rule: "rule", repository: .init(owner: "stack", name: "a"), interface: nil) == check)
        }

        func readme(_ output: Swift.String, status: Swift.Int = 1) -> Sweep::Sweep.Readme {
            Fleet.Sweep.Checks.readme(name: "a", owner: "stack", sha: sha, status: status, output: output, error: "")
        }

        @Test func `a README is red only once the generator had its turn, or where it cannot write`() {
            let output = #"{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":0,"handwritten":null}"#
            let red = readme(output)
            #expect(Fleet.Sweep.Reports.writes(red, output: output))
            let pushed = Fleet.Sweep.Reports.readme(red, after: .pushed(sha))
            #expect(pushed.check.state == .notrun)
            #expect(pushed.check.detail == "the generator wrote the README again, as 000000000; the next sweep judges it")
            #expect(pushed.findings == nil)
            #expect(pushed.check.owed == .written)
            let moved = Fleet.Sweep.Reports.readme(red, after: .moved("main moved")).check
            #expect(moved.state == .notrun)
            #expect(moved.owed == .moved)
            let refused = Fleet.Sweep.Reports.readme(red, after: .refused("no token"))
            #expect(refused.check.state == .red)
            #expect(refused.check.owed == nil)
            #expect(refused.check.detail == "README-GENERATED 1; the generated README was not taken: no token")
            #expect(refused.findings?.generated == 1)
        }

        @Test func `a README with a person's text is red with that text, and is not written`() {
            let output = #"{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":1,"handwritten":"`## Limits`"}"#
            let red = readme(output)
            #expect(red.check.state == .red)
            #expect(red.check.detail == "README-GENERATED 1; the generator does not write `## Limits`")
            #expect(!Fleet.Sweep.Reports.writes(red, output: output))
            #expect(Fleet.Sweep.Reports.renews(red, output: output))
            let pushed = Fleet.Sweep.Reports.readme(red, renewed: .pushed(sha))
            #expect(pushed.check.state == .red)
            #expect(pushed.findings == red.findings)
            #expect(pushed.check.detail == red.check.detail + "; the generator's lines are renewed, as 000000000")
            for outcome in [Fleet.Sweep.Harness.Push.Outcome.moved("main moved"), .refused("main moved")] {
                let left = Fleet.Sweep.Reports.readme(red, renewed: outcome).check
                #expect(left.state == .red)
                #expect(left.detail == red.check.detail + "; the generator's lines are not renewed: main moved")
            }
            var long = red
            long.check.detail = Swift.String(repeating: "a", count: 300)
            let cut = Fleet.Sweep.Reports.readme(long, renewed: .pushed(sha)).check.detail
            #expect(cut.count == 300)
            #expect(cut.hasSuffix("a; the generator's lines are renewed, as 000000000"))
        }

        @Test func `a README without the interface of its head is not measured, and one without an original has nothing to judge`() {
            let stale = readme(#"{"state":"red","README-GENERATED":0,"README-INTERFACE-STALE":1,"README-NOTICE":0}"#)
            #expect(stale.check.state == .notrun)
            #expect(stale.check.detail == Fleet.Sweep.Checks.unread)
            let red = readme(#"{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0}"#)
            #expect(Fleet.Sweep.Reports.readme(red, read: .notrun) == .init(check: stale.check))
            #expect(Fleet.Sweep.Reports.readme(red, read: .green) == red)
            var forked = red
            forked.check.owner = Fleet.forks
            #expect(Fleet.Sweep.Reports.readme(forked, read: .notrun) == forked)
            let output = #"{"state":"empty","ground":"a fork","README-GENERATED":0,"README-INTERFACE-STALE":0,"README-NOTICE":0}"#
            let fork = readme(output, status: 0)
            #expect(fork.check.state == .empty)
            #expect(fork.check.detail == "a fork")
            #expect(!Fleet.Sweep.Reports.writes(fork, output: output))
        }

        @Test func `a command that could not run gives notrun with its first error`() {
            let line = Fleet.Sweep.Reports.conformances(name: "a", owner: "stack", sha: sha, status: 2, output: "", error: "\nrule codes conformances: Package.swift names no package\n")
            #expect(line.state == .notrun)
            #expect(line.detail == "rule codes conformances: Package.swift names no package")
            let silent = Fleet.Sweep.Reports.coverage(name: "a", owner: "stack", sha: sha, status: 137, output: "", error: "")
            #expect(silent.detail == "rule codes coverage --json ended with 137")
        }

        @Test func `the laws line names each protocol without laws and each law no test ran, with its file`() {
            let output = """
                {"protocol":"A.Kept","file":"Sources/A/A.swift","laws":1,"state":"with laws"}
                {"protocol":"A.Bare","file":"Sources/A/A.swift","laws":0,"state":"without laws"}
                {"law":"A.Laws.idle(_:)","file":"Tests/Support/A.Laws.swift","count":0,"state":"never executed"}
                {"package":"a","state":"red","protocols":2,"without laws":1,"laws":1,"never executed":1,"absent":0}
                """
            let line = Fleet.Sweep.Reports.laws(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "")
            #expect(line.state == .red)
            #expect(
                line.detail
                    == "1 of 2 protocols have no law function; 1 of 1 law functions never ran: A.Bare (Sources/A/A.swift), A.Laws.idle(_:) (Tests/Support/A.Laws.swift)"
            )
            let failed = Fleet.Sweep.Reports.laws(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "", passed: false)
            #expect(failed.state == .notrun)
        }

        @Test func `a laws line with more findings than it holds says how many it leaves out`() {
            let bare = (0..<40).map { #"{"protocol":"A.Bare\#($0)","file":"Sources/A/A.Bare\#($0).swift","laws":0,"state":"without laws"}"# }
            let output = (bare + [#"{"package":"a","state":"red","protocols":40,"without laws":40,"laws":0,"never executed":0,"absent":0}"#]).joined(separator: "\n")
            let line = Fleet.Sweep.Reports.laws(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "")
            #expect(line.detail.count <= 1000)
            #expect(line.detail.hasSuffix(" more"))
        }

        @Test func `a package without a protocol others can conform to does not apply`() {
            let output = #"{"package":"a","state":"empty","protocols":0,"without laws":0,"laws":0,"never executed":0,"absent":0}"#
            let line = Fleet.Sweep.Reports.laws(name: "a", owner: "stack", sha: sha, status: 0, output: output, error: "")
            #expect(line.state == .empty)
            #expect(line.detail == "no public protocol to judge")
            let unjudged = output.replacing(#""laws":0,"#, with: #""not judged":3,"laws":0,"#)
            #expect(
                Fleet.Sweep.Reports.laws(name: "a", owner: "stack", sha: sha, status: 0, output: unjudged, error: "").detail
                    == "no public protocol to judge; 3 protocols not judged"
            )
        }

        @Test func `the conformances line counts the findings, and the interface line the last thing census said`() {
            let output = #"{"package":"A","state":"red","types":12,"possible and missing":2,"declared and inferred":1,"unknown":0,"absent":0}"#
            let line = Fleet.Sweep.Reports.conformances(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "")
            #expect(line.detail == "12 types: 2 possible and missing, 1 declared and inferred, 0 not asked")
            let read = Fleet.Sweep.Reports.interface(name: "a", owner: "stack", sha: sha, status: 0, error: "Building\nrule-codes/a: 41 symbols in 2 modules\n")
            #expect(read.state == .green)
            #expect(read.detail == "rule-codes/a: 41 symbols in 2 modules")
            #expect(Fleet.Sweep.Reports.interface(name: "a", owner: "stack", sha: sha, status: 1, error: "").state == .notrun)
        }

        @Test func `the tests counted are those of the named packages and of every package below them`() {
            typealias Node = Fleet.Composition.Plan.Node
            let nodes: [Node] = [
                .init(name: "a", kind: .atom, files: 1, dependencies: []),
                .init(name: "b", kind: .atom, files: 1, dependencies: ["a"]),
                .init(name: "c", kind: .atom, files: 1, dependencies: ["b"]),
                .init(name: "d", kind: .atom, files: 1, dependencies: ["a"]),
            ]
            #expect(Fleet.Sweep.Reports.tested(["c"], in: nodes) == ["a", "b", "c"])
            #expect(Fleet.Sweep.Reports.tested([], in: nodes).isEmpty)
        }

        @Test func `a device platform builds the scheme of the whole package, and admits a package for apple`() {
            let many = #"{"workspace":{"name":"a","schemes":["A","A Tests","a-Package"]}}"#
            #expect(Fleet.Sweep.Device.scheme(listed: "Resolving packages\n" + many) == "a-Package")
            #expect(Fleet.Sweep.Device.scheme(listed: #"{"workspace":{"schemes":["A"]}}"#) == "A")
            #expect(Fleet.Sweep.Device.scheme(listed: #"{"workspace":{"schemes":["A","B"]}}"#) == nil)
            #expect(Fleet.Sweep.Device.visionos.destination == "visionOS")
            typealias Node = Fleet.Composition.Plan.Node
            let nodes: [Node] = [
                .init(name: "a", kind: .atom, files: 3, dependencies: []),
                .init(name: "b", kind: .atom, files: 3, dependencies: [], platforms: ["apple", "linux"]),
                .init(name: "c", kind: .atom, files: 3, dependencies: [], platforms: ["linux"]),
            ]
            let groups = Fleet.Sweep.Groups(nodes: nodes, platform: "ios", budget: 100, most: 4)
            #expect(groups.parts.first?.tested == ["a", "b"])
            #expect(groups.excepted == [.init(name: "c", detail: "its inventory row names platforms without ios: linux")])
        }

        @Test func `several device platforms are one plan, and a package stays when one of them admits it`() {
            #expect(Fleet.Sweep.Device.named("ios,watchos") == [.ios, .watchos])
            #expect(Fleet.Sweep.Device.named("tvos") == [.tvos])
            for refused in ["", "ios,macos", "ios,ios", "ios,", "linux"] { #expect(Fleet.Sweep.Device.named(refused).isEmpty) }
            typealias Node = Fleet.Composition.Plan.Node
            let nodes: [Node] = [
                .init(name: "a", kind: .atom, files: 3, dependencies: [], platforms: ["watchos"]),
                .init(name: "c", kind: .atom, files: 3, dependencies: [], platforms: ["linux"]),
            ]
            let groups = Fleet.Sweep.Groups(nodes: nodes, platform: "ios,watchos", budget: 100, most: 4)
            #expect(groups.parts.map(\.id) == ["devices-01", "excepted"])
            #expect(groups.parts.first?.tested == ["a"])
            #expect(groups.excepted.map(\.name) == ["c"])
        }
    }

    extension `Fleet.Sweep.Reports Tests` {
        typealias Reports = Fleet.Sweep.Reports

        @Test func `the interface line says what census said, or how it ended`() {
            func line(_ status: Swift.Int, _ error: Swift.String) -> Sweep::Sweep.Check { Reports.interface(name: "a", owner: "stack", sha: sha, status: status, error: error) }
            #expect(line(0, "a\nread 3 modules\n \n").detail == "read 3 modules")
            #expect(line(0, "").detail == "the interface is read")
            #expect(line(2, "a\nno compiler\n").detail == "no compiler")
            #expect(line(2, "").detail == "census interface ended with 2")
            #expect([line(0, "").state, line(2, "").state] == [.green, .notrun])
        }

        @Test func `the README command checks unless it writes, and reads an interface where there is one`() {
            let slug = Fleet.Repository.Slug(owner: "stack", name: "a")
            #expect(Reports.readme(rule: "rule", repository: slug, interface: nil) == ["rule", "codes", "readme", "--repository", "stack/a", "--check", "--json"])
            #expect(Reports.readme(rule: "rule", repository: slug, interface: "i", checking: false) == ["rule", "codes", "readme", "--repository", "stack/a", "--interface", "i"])
        }

        @Test func `a README nothing can push stays owed, without its findings`() {
            let held = Reports.readme(readme(#"{"package":"a","state":"red"}"#), without: "TOKEN")
            #expect(held.check.state == .notrun)
            #expect(held.check.detail == "the README is owed: TOKEN is not set, so nothing pushes to \(held.check.owner)")
            #expect(held.findings == nil)
        }

        @Test func `counts a command leaves out are zero`() {
            let bare = #"{"package":"A","state":"green"}"#
            func detail(_ line: (Swift.String, Swift.String, Git.Object.ID, Swift.Int, Swift.String, Swift.String) -> Sweep::Sweep.Check) -> Swift.String {
                line("a", "stack", sha, 0, bare, "").detail
            }
            #expect(detail { Reports.coverage(name: $0, owner: $1, sha: $2, status: $3, output: $4, error: $5) } == "0 of 0 functions never ran; 0 of 0 lines ran")
            #expect(detail { Reports.conformances(name: $0, owner: $1, sha: $2, status: $3, output: $4, error: $5) } == "0 types: 0 possible and missing, 0 declared and inferred, 0 not asked")
            #expect(detail { Reports.laws(name: $0, owner: $1, sha: $2, status: $3, output: $4, error: $5) } == "0 of 0 protocols have no law function; 0 of 0 law functions never ran")
        }

        @Test func `a package without a value type has no conformance to miss`() {
            let line = Reports.conformances(name: "a", owner: "stack", sha: sha, status: 0, output: #"{"package":"A","state":"empty"}"#, error: "")
            #expect(line.state == .empty)
            #expect(line.detail == "no public value type")
        }

        @Test(arguments: [("", "ended with 2"), ("no Package.swift\n", "no Package.swift")])
        func `a command without a package line did not run, for the reason it gives`(error: Swift.String, detail: Swift.String) {
            for line in [
                Reports.coverage(name: "a", owner: "stack", sha: sha, status: 2, output: "", error: error),
                Reports.conformances(name: "a", owner: "stack", sha: sha, status: 2, output: "", error: error),
                Reports.laws(name: "a", owner: "stack", sha: sha, status: 2, output: "", error: error),
            ] {
                #expect(line.state == .notrun)
                #expect(line.detail.hasSuffix(detail))
            }
            #expect(Reports.notrun(name: "a", owner: "stack", sha: sha, detail: "why").detail == "why")
        }

        @Test func `the package line is the last whole one with a name and a known state`() {
            let line = #"{"package":"A","state":"green","tests passed":false}"#
            #expect(!Reports.passed("\(line)\n{\"state\":\"red\"}\n{broken", status: 1))
            #expect(Reports.passed(#"{"package":"A","state":"green"}"#, status: 0))
            #expect(!Reports.passed(#"{"package":"A","state":"green"}"#, status: 2))
            #expect(!Reports.passed(#"{"package":"A","state":"notrun"}"#, status: 0))
            #expect(!Reports.passed("no line", status: 0))
        }

        @Test func `a finding of the laws that cannot be read, or that names nothing, is passed over`() {
            let output = """
                {"never executed" broken
                {"state":"never executed"}
                {"protocol":"A.P","state":"without laws","file":"A.swift"}
                {"law":"A.l()","state":"never executed","file":"B.swift"}
                {"law":"A.m()","state":"executed","file":"B.swift"}
                """
            #expect(Reports.findings(in: output) == ["A.P (A.swift)", "A.l() (B.swift)"])
        }

        @Test func `a package that two others need, or that the plan does not hold, is counted once`() {
            let nodes: [Fleet.Composition.Plan.Node] = [
                .init(name: "a", kind: nil, files: 1, dependencies: ["b", "c"]), .init(name: "b", kind: nil, files: 1, dependencies: ["d"]),
                .init(name: "c", kind: nil, files: 1, dependencies: ["d"]),
            ]
            #expect(Reports.tested(["a"], in: nodes) == ["a", "b", "c", "d"])
        }
    }

    extension `Fleet.Sweep.Reports Tests` {
        @Test func `tests that fail without a compile error where no function ran give the command's own reason`() {
            let output = #"{"package":"A","state":"red","functions":0,"tests passed":false}"#
            let line = Reports.coverage(name: "a", owner: "stack", sha: sha, status: 1, output: output, error: "")
            #expect(line.state == .notrun)
            #expect(line.detail == "rule codes coverage --json ended with 1")
        }
    }

    extension `Fleet.Sweep.Reports Tests` {
        @Test func `a finding that just fits is listed, and one longer is counted`() {
            let counts = "0123456789"
            func listed(_ length: Swift.Int) -> Swift.String { Reports.listed([Swift.String(repeating: "a", count: length)], after: counts, by: ", ") }
            #expect(listed(940) == counts + ": " + Swift.String(repeating: "a", count: 940))
            #expect(listed(941) == counts + "; and 1 more")
        }
    }
#endif
