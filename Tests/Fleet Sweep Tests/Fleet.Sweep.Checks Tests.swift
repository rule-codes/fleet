#if Command
    import Git
    import JSON
    import Fleet
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Checks Tests` {
        let sha = Git.Object.ID(rawValue: "000000000000000000000000000000000000000a")!

        func allocations(_ output: Swift.String, status: Swift.Int = 1, error: Swift.String = "") -> Sweep.Allocations {
            Fleet.Sweep.Checks.allocations(name: "kit", owner: "stack", sha: sha, status: status, output: output, error: error)
        }

        func readme(_ output: Swift.String, status: Swift.Int = 0, error: Swift.String = "") -> Sweep.Readme {
            Fleet.Sweep.Checks.readme(name: "kit", owner: "stack", sha: sha, status: status, output: output, error: error)
        }

        @Test func `a count tells each cause of what is not counted, and its failures by reason`() {
            let checked = allocations(
                """
                {cut
                {"target":"Kit","declaration":"Kit.a()","reason":"its call was stopped","cause":"tool failed"}
                {"target":"Kit","declaration":"Kit.b()","reason":"its call printed no count","cause":"tool failed"}
                {"target":"Kit","declaration":"Kit.c()","reason":"its call printed no count","cause":"tool failed"}
                {"target":"Kit","declaration":"Kit.d()","reason":"its written call does not build","cause":"written call failed"}
                {"target":"Kit","declaration":"Kit.e()","reason":"takes inout","cause":"another cause"}
                {"package":"kit","state":"red","absent":2,"compared":"1 fewer than before"}
                """,
                error: "one call was stopped\nmore\n"
            )
            #expect(checked.state == .red)
            #expect(
                checked.detail
                    == "0 calls counted, 0 over, 1 to count by hand, 3 the tool failed on, 1 with a hand-written call and no count, 5 not counted without a recorded reason, 2 not on the platform of the count; 1 fewer than before (its call printed no count 2, its call was stopped 1); one call was stopped"
            )
            #expect(checked.lines.count == 5)
        }

        @Test func `a count passes over a reason that does not count, and keeps a declaration that carries the record of its place`() {
            let checked = allocations(
                """
                {"target":"Kit","declaration":"Kit.a()","reason":"takes inout","cause":"count by hand","recorded":"a device","state":"place","check":"uncounted","place":"Kit Kit.a()","digest":"1","list":"reasoned","code":"func a()"}
                {"state":"reason that does not count","place":"Kit Kit.b()","digest":"2","cause":"its code changed or is gone","reason":"a device"}
                {"package":"kit","state":"green","places":1,"places per list":{"reasoned":1},"reasons that count":1,"reasons that do not count":1}
                """,
                status: 0
            )
            #expect(checked.state == .green)
            #expect(checked.lines.count == 1)
            #expect(checked.detail == "0 calls counted, 0 over, 0 to count by hand, 0 the tool failed on, 1 with a recorded reason")
        }

        @Test func `a count that could not run and says nothing gives how it ended, or what it did count`() {
            #expect(allocations("", status: 3).detail == "rule codes allocations --count ended with 3")
            #expect(allocations(#"{"package":"kit","state":"offplatform"}"#, status: 0).state == .notrun)
            #expect(allocations(#"{"package":"kit","state":"green"}"#, status: 2).state == .notrun)
            let silent = allocations(#"{"package":"kit","state":"notrun"}"#, status: 2)
            #expect(silent.state == .notrun)
            #expect(silent.detail == "0 calls counted, 0 over, 0 to count by hand, 0 the tool failed on")
        }

        @Test func `a line of a count that is not one of its kinds makes the count notrun`() {
            let checked = allocations("{\"target\":\"Kit\"}\n" + #"{"package":"kit","state":"green"}"#, status: 0)
            #expect(checked.state == .notrun)
            #expect(checked.detail.hasPrefix("a line of rule codes allocations --count is not one of its kinds: "))
        }

        @Test func `a hidden function that cannot be read makes the check notrun, and lines that are no JSON are passed over`() {
            let counts = #"{"package":"kit","functions":3,"hidden":1,"unknown":0,"clean":2,"task local":0,"global":1,"clock":0,"random":0,"environment":0,"files":0,"network":0,"processes":0}"#
            let unread = Fleet.Sweep.Checks.hidden(name: "kit", owner: "stack", sha: sha, key: "k", status: 0, output: "{cut\n\(counts)\n{\"function\":\"Kit.a()\"}\n", error: "")
            #expect(unread.check.state == .notrun)
            #expect(unread.check.detail.hasPrefix("a function of rule codes hidden --json is not read: "))
            #expect(unread.key == "k")
        }

        static func place(_ check: Swift.String, _ list: Swift.String, _ line: Swift.Int) -> Swift.String {
            #"{"state":"place","check":"\#(check)","place":"p\#(line)","digest":"d","list":"\#(list)","file":"Sources/A.swift","line":\#(line),"code":"a!"}"#
        }

        static func totals(_ places: Swift.Int, reasons: Swift.Int) -> Swift.String {
            #"{"places":\#(places),"places per list":{},"reasons that count":\#(reasons),"reasons that do not count":0}"#
        }

        @Test(
            arguments: [
                ([], 0, Sweep.State.green, "0 of 0 places left, 0 reasons that count"),
                (["finding"], 0, .red, "1 of 1 places left (1 finding), 0 reasons that count: Sources/A.swift:0"),
                (["stated", "undecided"], 1, .red, "1 of 2 places left (1 undecided, 1 stated), 1 reasons that count: Sources/A.swift:1"),
                (["stated", "harmless"], 2, .green, "0 of 2 places left (1 stated, 1 harmless), 2 reasons that count"),
                (
                    Swift.Array(repeating: "finding", count: 7), 0, .red,
                    "7 of 7 places left (7 finding), 0 reasons that count: Sources/A.swift:0, Sources/A.swift:1, Sources/A.swift:2, Sources/A.swift:3, Sources/A.swift:4 and 2 more"
                ),
            ]
        )
        func `places are red while one is a finding or undecided, and show how many are stated and harmless`(
            _ lists: [Swift.String],
            _ reasons: Swift.Int,
            _ state: Sweep.State,
            _ detail: Swift.String
        ) {
            let output = (lists.enumerated().map { Self.place("traps", $0.element, $0.offset) } + [Self.totals(lists.count, reasons: reasons)]).joined(separator: "\n")
            let check = Fleet.Sweep.Checks.places(of: .traps, name: "kit", owner: "stack", sha: sha, status: 0, output: output, error: "")
            #expect(check.state == state)
            #expect(check.detail == detail)
        }

        @Test(arguments: [("unreasoned", Sweep.State.red), ("reasoned", .green)])
        func `a place that switches off the check for data races is red without a reason`(_ list: Swift.String, _ state: Sweep.State) {
            let output = "\(Self.place("waivers", list, 3))\n\(Self.totals(1, reasons: 0))"
            #expect(Fleet.Sweep.Checks.places(of: .waivers, name: "kit", owner: "stack", sha: sha, status: 0, output: output, error: "").state == state)
        }

        @Test func `places that were not measured are neither red nor green`() {
            func said(_ status: Swift.Int, _ output: Swift.String, _ error: Swift.String = "") -> Sweep.Check {
                Fleet.Sweep.Checks.places(of: .traps, name: "kit", owner: "stack", sha: sha, status: status, output: output, error: error)
            }
            let unread = said(2, Self.totals(0, reasons: 0), "rule codes traps: the reasons were not read\n")
            #expect(unread.state == .notrun)
            #expect(unread.detail == "rule codes traps: the reasons were not read")
            #expect(said(0, "").state == .notrun)
            #expect(said(0, "").detail == "rule codes traps --json ended with 0")
            #expect(said(0, "\(Self.place("traps", "finding", 1))\n\(Self.totals(2, reasons: 0))").state == .notrun)
        }

        @Test func `a check of secrets that fails is notrun, and one without its numbers counts none`() {
            let silent = Fleet.Sweep.Checks.secrets(name: "kit", owner: "stack", sha: sha, status: 2, output: #"{"package":"kit","marked":1}"#, error: "")
            #expect(silent.state == .notrun)
            #expect(silent.detail == "rule codes secrets --json ended with 2")
            let bare = Fleet.Sweep.Checks.secrets(name: "kit", owner: "stack", sha: sha, status: 0, output: #"{"package":"kit","marked":1}"#, error: "")
            #expect(bare.state == .green)
            #expect(bare.detail == "1 functions take a secret: 0 steps depend on it, 0 unknown")
        }

        static func place(_ list: Swift.String, _ line: Swift.Int, kind: Swift.String = "comparison", file: Swift.String = "Sources/Kit/Kit.swift") -> Swift.String {
            "{\"state\":\"place\",\"check\":\"break\",\"place\":\"Kit.swift \(line)\",\"digest\":\"1\",\"list\":\"\(list)\",\"file\":\"\(file)\",\"line\":\(line),\"code\":\"a < b\",\"kind\":\"\(kind)\"}\n"
        }

        func breaks(_ places: Swift.String, _ counts: Swift.String = #"{"breaks":4,"places":1}"#, status: Swift.Int = 0, error: Swift.String = "") -> Sweep.Check {
            Fleet.Sweep.Checks.breaks(name: "kit", owner: "stack", sha: sha, status: status, output: places + counts + "\n", error: error)
        }

        @Test func `a package is red with the file and line of each change no test notices and of code no test runs, reason or not`() {
            let found = Self.place("unnoticed", 9) + Self.place("reasoned", 4) + Self.place("unrun", 2, kind: "unrun", file: "Sources/Kit/A.swift") + Self.place("not measured", 9)
            let red = breaks(found + Self.place("answered", 30) + Self.place("refused", 31))
            #expect(red.state == .red)
            #expect(red.detail == "3 of 4 changes noticed by no test, 1 stretches of code run by no test: Sources/Kit/A.swift:2; Sources/Kit/Kit.swift:4,9")
        }

        @Test func `a package is green when a test notices every change, and empty when it has none`() {
            #expect(breaks(Self.place("answered", 3) + Self.place("refused", 5)).state == .green)
            #expect(breaks("").detail == "a test notices each of 4 changes, and the tests run all the code")
            #expect(breaks("", #"{"breaks":0,"places":0}"#).state == .empty)
            #expect(breaks(Self.place("unrun", 2, kind: "unrun"), #"{"breaks":0,"places":1}"#).state == .red)
        }

        @Test func `a package that is not judged whole is notrun, never red or green`() {
            let refused = Fleet.Sweep.Checks.breaks(name: "kit", owner: "stack", sha: sha, status: 2, output: #"{"state":"unmeasured","reason":"the tests fail:\nerror: no"}"# + "\n", error: "other")
            #expect((refused.state, refused.detail) == (.notrun, "the tests fail: error: no"))
            #expect(breaks("", "", error: "it stopped").detail == "it stopped")
            #expect(breaks("", "").detail == "rule codes break --json ended with 0")
            let waiting = breaks(Self.place("unnoticed", 9), #"{"breaks":4,"not judged yet":3,"places":1}"#)
            #expect((waiting.state, waiting.detail) == (.notrun, "3 of 4 changes are not judged yet"))
            let unbuilt = breaks(
                "",
                error: "rule codes break: Shim is not measured: Sources/Shim holds no Swift file\nrule codes break: Kit Glue is not measured: the tests are built without its code\n"
            )
            #expect((unbuilt.state, unbuilt.detail) == (.notrun, "the tests are built without the code of Kit Glue"))
            #expect(breaks("", error: "rule codes break: Shim is not measured: Sources/Shim holds no Swift file\n").state == .green)
        }

        @Test func `the places sent to census are each place and the closing line, and nothing else`() {
            let output = Self.place("unnoticed", 9) + #"{"stretches":4,"unrun":0}"# + "\n" + #"{"breaks":4,"not judged yet":2,"places":1}"# + "\n"
            #expect(Fleet.Sweep.Checks.places(in: output).map { $0["breaks"].isNull } == [true, false])
            #expect(Fleet.Sweep.Checks.waiting(in: output) == 2)
            #expect(Fleet.Sweep.Checks.waiting(in: "") == 0)
        }

        @Test func `a README check without its counts or its state is notrun with how it ended`() {
            let counts = #""README-GENERATED":1,"README-INTERFACE-STALE":0"#
            #expect(readme("", status: 1).check.detail == "rule codes readme --check ended with 1")
            #expect(readme(#"{"state":"green"}"#).check.state == .notrun)
            #expect(readme("{\"state\":\"else\",\(counts)}").check.state == .notrun)
            #expect(readme("{\"state\":\"red\",\(counts)}", status: 2, error: "it stopped").check.detail == "it stopped")
            let red = readme("{cut\n{\"state\":\"red\",\"handwritten\":\"its history\",\(counts)}", status: 1)
            #expect(red.check.state == .red)
            #expect(red.check.detail == "README-GENERATED 1; the generator does not write its history")
            let two = #"{"state":"red","README-GENERATED":2,"README-INTERFACE-STALE":0}"#
            #expect(readme(two, status: 1).check.detail == "README-GENERATED 2")
        }

        @Test func `a repository that is not fetched is notrun in each of its checks`() {
            let notrun = Fleet.Sweep.Checks.notrun(name: "kit", owner: "stack", sha: sha, detail: "not fetched")
            #expect(notrun.allocations.state == .notrun)
            #expect(notrun.allocations.detail == "not fetched")
            #expect(notrun.validate.state == .notrun)
            #expect(notrun.validate.detail == "not fetched")
            #expect(notrun.readme.check == notrun.validate)
        }
    }
#endif
