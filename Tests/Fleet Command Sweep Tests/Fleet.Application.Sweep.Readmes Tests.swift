#if Command
    import Fleet_Command_Test_Support
    import File_System
    import JSON
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Sweep.Readmes Tests` {
        @Test(.hang)
        func `a README the generator changed is committed to main and judged by the next sweep, and only a refused or a person's one is red`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-readmes-tests", key: "", suffix: "")
            let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-readmes-"))"
            defer { Fleet.Application.Sweep.remove(root) }
            let site = "\(root)/site"
            let work = "\(root)/work"
            try Fleet.Application.Compose.make("\(work)/readmes")
            var heads: [Swift.String: Swift.String] = [:]
            for name in ["changed", "green", "moved", "person"] {
                heads[name] = try await Fleet.Application.Sweep.Push.Test.remote(name, site: site, scratch: "\(root)/scratch")
            }
            heads["refused"] = Swift.String(repeating: "1", count: 40)
            for name in ["changed", "moved", "refused"] {
                try Fleet.Application.Compose.write("# \(name)\n\nLicence: AGPL.\n", at: "\(work)/readmes/\(name).md")
            }
            try Fleet.Application.Compose.write("moved\n", at: "\(root)/scratch/moved/Fixture.txt")
            _ = try await Fleet.Application.Sweep.Push.Test.git(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qam", "moved"], at: "\(root)/scratch/moved")
            _ = try await Fleet.Application.Sweep.Push.Test.git(["push", "-q", "\(site)/rule-codes/moved", "main"], at: "\(root)/scratch/moved")
            let lines = heads.sorted { $0.key < $1.key }.map { name, sha in
                let count = name == "green" ? 0 : 1
                return #"{"name":"\#(name)","owner":"rule-codes","sha":"\#(sha)","state":"\#(count == 0 ? "green" : "red")","detail":"README-GENERATED \#(count)","#
                    + #""README-GENERATED":\#(count),"README-INTERFACE-STALE":0,"README-NOTICE":0}"#
            }
            try Fleet.Application.Compose.write(lines.joined(separator: "\n") + "\n", at: "\(work)/readme-1.jsonl")

            var command = Fleet.Application.Sweep.Readmes(work: work, site: "file://\(site)", run: "https://run")
            try await command.run()

            let after = try Fleet.Application.Sweep.lines("\(work)/readme-1.jsonl")
            #expect(after.map { Swift.String($0["name"]) } == ["changed", "green", "moved", "person", "refused"])
            #expect(after.map { Swift.String($0["state"]) } == ["notrun", "green", "notrun", "red", "red"])
            let changed = "\(site)/rule-codes/changed"
            let main = try await Fleet.Application.Sweep.Push.Test.git(["rev-parse", "main"], at: changed)
            #expect(Swift.String(after[0]["detail"]).contains(main.prefix(9)))
            #expect(try await Fleet.Application.Sweep.Push.Test.git(["rev-parse", "main^"], at: changed) == heads["changed"])
            #expect(try await Fleet.Application.Sweep.Push.Test.git(["log", "-1", "--format=%s", "main"], at: changed) == "Write README.md again (generated)")
            let body = try await Fleet.Application.Sweep.Lint.run(["git", "-C", changed, "log", "-1", "--format=%b", "main"]).out
            #expect(body.contains("https://run\n[skip ci]"))
            let files = try await Fleet.Application.Sweep.Lint.run(["git", "-C", changed, "diff", "--name-only", "main^", "main"]).out
            #expect(files == "README.md\n")
            let written = try await Fleet.Application.Sweep.Lint.run(["git", "-C", changed, "show", "main:README.md"]).out
            #expect(written == "# changed\n\nLicence: AGPL.\n")
            #expect(Swift.String(after[2]["detail"]).contains("main moved"))
            #expect(try await Fleet.Application.Sweep.Push.Test.git(["log", "-1", "--format=%s", "main"], at: "\(site)/rule-codes/moved") == "moved")
            #expect(try await Fleet.Application.Sweep.Push.Test.git(["log", "-1", "--format=%s", "main"], at: "\(site)/rule-codes/person") == "first")
            #expect(Swift.String(after[4]["detail"]).contains("the generated README was not taken"))
            #expect(Swift.Int(after[4]["README-GENERATED"]) == 1)
        }

        #if !os(Windows)
            @Test(.hang)
            func `the command says what became of each red README, names its run in the commit and leaves no checkout`() async throws {
                let stage = try Fleet.Application.Stage()
                let site = "\(stage.root)/site"
                let sha = try await Fleet.Application.Sweep.Push.Test.remote("changed", site: site, scratch: "\(stage.root)/scratch")
                try stage.write("# changed\n", to: "work/readmes/changed.md")
                try stage.write("left by a run that was stopped\n", to: "work/readmecheckouts/changed/.git/HEAD")
                try stage.write(
                    #"{"name":"changed","owner":"rule-codes","sha":"\#(sha)","state":"red","detail":"README-GENERATED 1","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0}"# + "\n",
                    to: "work/readme-1.jsonl"
                )
                let ended = try await stage.run("sweep", "readmes", "--site", "file://\(site)", "--run", "https://run")
                #expect(ended.out.hasPrefix("rule-codes/changed\tnotrun\tthe generator wrote the README again, as "))
                let message = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/changed", "log", "-1", "--format=%B", "main"]).out
                #expect(message.hasPrefix("Write README.md again (generated)\n") && message.contains("https://run\n[skip ci]"))
                #expect(try !stage.exists("work/readmecheckouts"))
            }

            @Test(.hang, arguments: [("€1,000", true), ("€2,000", false), ("about €1,000", false)])
            func `the licence line is renewed in the README that main holds now, and only where the generator wrote it`(price: Swift.String, renews: Swift.Bool) async throws {
                let stage = try Fleet.Application.Stage()
                let site = "\(stage.root)/site"
                let scratch = "\(stage.root)/scratch/own"
                let sha = try await Fleet.Application.Sweep.Push.Test.remote("own", site: site, scratch: "\(stage.root)/scratch")
                func readme(_ price: Swift.String, _ own: Swift.String) -> Swift.String {
                    "# own\n\nLicence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from \(price) a year.\n\n## Limits\n\n\(own)\n"
                }
                try stage.write(readme(price, "Written since."), to: "scratch/own/README.md")
                _ = try await Fleet.Application.Sweep.Push.Test.git(["add", "-A"], at: scratch)
                _ = try await Fleet.Application.Sweep.Push.Test.git(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "moved"], at: scratch)
                _ = try await Fleet.Application.Sweep.Push.Test.git(["push", "-q", "\(site)/rule-codes/own", "main"], at: scratch)
                try stage.write(readme("€2,000", "By hand."), to: "work/readmes/licence/own.md")
                try stage.write(
                    #"{"name":"own","owner":"rule-codes","sha":"\#(sha)","state":"red","detail":"README-GENERATED 1","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0}"# + "\n",
                    to: "work/readme-1.jsonl"
                )
                let ended = try await stage.run("sweep", "readmes", "--site", "file://\(site)", "--run", "https://run")
                #expect(ended.out.hasPrefix("rule-codes/own\tred\tREADME-GENERATED 1; the generator's lines are \(renews ? "renewed, as " : "not renewed: README.md on main holds ")"))
                let line = try stage.text("work/readme-1.jsonl")
                #expect(line.contains(#""state":"red""#) && line.contains(#""README-GENERATED":1"#))
                let message = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/own", "log", "-1", "--format=%B", "main"]).out
                if renews {
                    #expect(message.hasPrefix("Renew the generator's lines of README.md (generated)\n") && message.contains("https://run\n[skip ci]"))
                } else {
                    #expect(message.hasPrefix("moved\n"))
                }
                let written = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/own", "show", "main:README.md"]).out
                #expect(written == readme(renews ? "€2,000" : price, "Written since."))
            }

            @Test(.hang)
            func `on GitHub the command says for each organization that no token was given`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("", to: "work/readme-1.jsonl")
                let tokens = ["PUSH_TOKEN_RULE_CODES": "", "PUSH_TOKEN_RULE_FORKS": "", "PUSH_TOKEN_RULE_INTERFACES": "", "PUSH_TOKEN_RULE_WORKS": "", "HOME": stage.root]
                let ended = try await stage.run("sweep", "readmes", environment: tokens)
                #expect(ended.out.split(separator: "\n").count { $0.hasPrefix("::warning::PUSH_TOKEN_RULE_") } == 4)
            }

            @Test(.hang)
            func `without a token for its organization a README is owed and no repository is red`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("# pair\n", to: "work/readmes/pair.md")
                let sha = Swift.String(repeating: "1", count: 40)
                try stage.write(
                    #"{"name":"pair","owner":"rule-forks","sha":"\#(sha)","state":"red","detail":"README-GENERATED 1","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0}"# + "\n",
                    to: "work/readme-1.jsonl"
                )
                let ended = try await stage.run("sweep", "readmes", environment: ["PUSH_TOKEN_RULE_FORKS": "", "HOME": stage.root])
                #expect(ended.out.contains("rule-forks/pair\tnotrun\tthe README is owed: PUSH_TOKEN_RULE_FORKS is not set, so nothing pushes to rule-forks\n"))
                #expect(try stage.text("work/readme-1.jsonl").contains(#""state":"notrun""#))
            }

            @Test(.hang)
            func `a folder that is absent and a line that is no README's are errors`() async throws {
                let stage = try Fleet.Application.Stage()
                let absent = try await stage.run("sweep", "readmes", "--work", "absent", exit: 2)
                #expect(absent.err.hasPrefix("rule codes sweep readmes: "))
                try stage.write("{}\n", to: "work/readme-1.jsonl")
                let ended = try await stage.run("sweep", "readmes", exit: 2)
                #expect(ended.err.contains("a line of readme-1.jsonl is no README's: "))
                #expect(try !stage.exists("work/readmecheckouts"))
            }
        #endif

        @Test(.hang)
        func `a package with no README gets its first one committed`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-first-readme-tests", key: "", suffix: "")
            let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-first-readme-"))"
            defer { Fleet.Application.Sweep.remove(root) }
            let site = "\(root)/site"
            let work = "\(root)/work"
            try Fleet.Application.Compose.make("\(work)/readmes")
            let head = try await Fleet.Application.Sweep.Push.Test.remote("new", site: site, scratch: "\(root)/scratch")
            try Fleet.Application.Compose.write("# new\n", at: "\(work)/readmes/new.md")
            try Fleet.Application.Compose.write(
                #"{"name":"new","owner":"rule-codes","sha":"\#(head)","state":"red","detail":"README-GENERATED 1","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0}"# + "\n",
                at: "\(work)/readme-1.jsonl"
            )
            var command = Fleet.Application.Sweep.Readmes(work: work, site: "file://\(site)", run: "")
            try await command.run()
            let main = "\(site)/rule-codes/new"
            let written = try await Fleet.Application.Sweep.Lint.run(["git", "-C", main, "show", "main:README.md"]).out
            #expect(written == "# new\n")
        }

        @Test
        func `the commit's message names the workflow run only where there is one`() {
            let message = Fleet.Application.Sweep.Readmes.message(run: "")
            #expect(message.hasPrefix("Write README.md again (generated)\n\nWritten by `rule codes readme` of rule "))
            #expect(message.hasSuffix(", from the interface the sweep read.\n[skip ci]"))
            #expect(Fleet.Application.Sweep.Readmes.message(run: "https://run").hasSuffix(".\nhttps://run\n[skip ci]"))
            #expect(Fleet.Application.Sweep.Readmes.renewal(run: "").hasSuffix(", from the published offer.\n[skip ci]"))
        }
    }
#endif
