#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Choose {
        @Suite(.hang) struct Test {
            private static func stage(state: Swift.String? = nil, graph: Swift.Bool = true) throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(#"[{"name": "json", "sha": "a1"}, {"name": "text", "sha": "b2"}, {"name": "web", "sha": "c3"}]"#, to: "work/heads.json")
                if graph {
                    try stage.write(#"[{"name": "text"}, {"name": "json", "deps": ["text"]}, {"name": "web"}]"#, to: "work/graph.json")
                }
                if let state { try stage.write(state, to: "work/last.json") }
                return stage
            }

            static let state =
                #"{"heads": {"json": "a1", "text": "b1", "web": "c3"}, "lint": {"json": "a1 id", "text": "b1 id", "web": "c3 id"}, "started": "2026-12-20T02:00:00Z", "record": "records/linux/7.json"}"#

            @Test func `without a last sweep every repository is owed a lint, and the whole fleet is tested`() async throws {
                let stage = try Self.stage(graph: false)
                let ended = try await stage.run("sweep", "choose", "--lint-id", "id", "--narrow")
                #expect(ended.out == "moved=true\nowed=3\nstarted=\nrecord=\nshards=[1]\nnarrow=false\ntested=\n")
                #expect(try stage.text("work/lint.json") == #"{"shards":[["json","text","web"]]}"# + "\n")
            }

            @Test func `another work directory is read and written`() async throws {
                let stage = try Self.stage()
                try stage.write(#"[{"name": "json", "sha": "a1"}]"#, to: "other/heads.json")
                let ended = try await stage.run("sweep", "choose", "--lint-id", "id", "--work", "other")
                #expect(ended.out.contains("owed=1\n"))
                #expect(try stage.exists("other/lint.json"))
            }

            @Test func `a head that moved is owed a lint, and its dependents are tested with it`() async throws {
                let stage = try Self.stage(state: Self.state)
                try stage.write(" id\n", to: "work/lintid")
                let ended = try await stage.run("sweep", "choose", "--narrow", "--checks", "--output", environment: ["GITHUB_OUTPUT": "\(stage.root)/output"])
                #expect(
                    ended.out == """
                        moved=true
                        owed=1
                        started=2026-12-20T02:00:00Z
                        record=records/linux/7.json
                        shards=[1]
                        narrow=true
                        tested=text json
                        checks=[1]
                        1 repositories to lint
                        Narrow: tests 2 repositories: text json
                        shards=[1]
                        checks=[1]
                        hidden=[]
                        places=[]
                        narrow=true

                        """
                )
                #expect(try stage.text("work/lint.json") == #"{"shards":[["text"]]}"# + "\n")
                #expect(try stage.text("work/checks.json") == #"{"shards":[["text","json"]]}"# + "\n")
                #expect(try stage.text("work/tested.txt") == "text json\n")
                #expect(try stage.text("output") == "shards=[1]\nchecks=[1]\nhidden=[]\nplaces=[]\nnarrow=true\n")
            }

            @Test func `outputs that no option asked for are empty, and nothing is narrow`() async throws {
                let stage = try Self.stage(state: Self.state)
                let ended = try await stage.run("sweep", "choose", "--without-lint", "--output", environment: ["GITHUB_OUTPUT": "\(stage.root)/output"])
                #expect(!ended.out.contains("Narrow"))
                #expect(ended.out.contains("owed=0\n"))
                #expect(try stage.text("output") == "shards=[]\nchecks=[]\nhidden=[]\nplaces=[]\nnarrow=false\n")
                #expect(try stage.text("work/tested.txt") == "\n")
            }

            @Test func `a named repository alone is linted, checked and counted, and --relint owes all`() async throws {
                let stage = try Self.stage(state: Self.state)
                let named = try await stage.run("sweep", "choose", "--lint-id", "id", "--only", "web", "--checks", "--hidden", "--toolchain", "swift-6.4")
                #expect(named.out.contains("owed=1\n"))
                #expect(named.out.hasSuffix("checks=[1]\nhidden=[1]\n"))
                #expect(try stage.text("work/checks.json") == #"{"shards":[["web"]]}"# + "\n")
                #expect(try stage.text("work/hidden.json").hasPrefix(#"{"shards":[["web"]],"keys":{"web":"swift-6.4 c3 "#))
                let all = try await stage.run("sweep", "choose", "--lint-id", "id", "--relint")
                #expect(all.out.contains("owed=3\n"))
            }

            @Test(arguments: [(900, 150), (3000, 256)])
            func `the checks are dealt into shards small enough to end within their time`(repositories: Int, shards: Int) async throws {
                let stage = try Self.stage(graph: false)
                let heads = (0..<repositories).map { #"{"name": "n\#($0)", "sha": "a1"}"# }.joined(separator: ", ")
                try stage.write("[\(heads)]", to: "work/heads.json")
                let ended = try await stage.run("sweep", "choose", "--without-lint", "--checks")
                #expect(ended.out.hasSuffix("checks=\(Fleet.Application.Sweep.Choose.numbers(shards))\n"))
            }

            @Test func `shards are counted from 1`() {
                #expect(Fleet.Application.Sweep.Choose.numbers(0) == "[]")
                #expect(Fleet.Application.Sweep.Choose.numbers(1) == "[1]")
                #expect(Fleet.Application.Sweep.Choose.numbers(3) == "[1,2,3]")
            }

            @Test func `a lint without the id of its rules is refused`() async throws {
                let stage = try Self.stage()
                let ended = try await stage.run("sweep", "choose", exit: 2)
                #expect(ended.err.contains("rule codes sweep choose: "))
                #expect(ended.err.contains("--lint-id is not given"))
            }
        }
    }
#endif
