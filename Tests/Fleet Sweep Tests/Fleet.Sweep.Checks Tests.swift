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

        @Test func `a check of secrets that fails is notrun, and one without its numbers counts none`() {
            let silent = Fleet.Sweep.Checks.secrets(name: "kit", owner: "stack", sha: sha, status: 2, output: #"{"package":"kit","marked":1}"#, error: "")
            #expect(silent.state == .notrun)
            #expect(silent.detail == "rule codes secrets --json ended with 2")
            let bare = Fleet.Sweep.Checks.secrets(name: "kit", owner: "stack", sha: sha, status: 0, output: #"{"package":"kit","marked":1}"#, error: "")
            #expect(bare.state == .green)
            #expect(bare.detail == "1 functions take a secret: 0 steps depend on it, 0 unknown")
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
            #expect(readme(two, status: 1).findings?.notice == .zero)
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
