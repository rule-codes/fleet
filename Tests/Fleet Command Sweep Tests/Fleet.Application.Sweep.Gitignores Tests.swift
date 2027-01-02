#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Sweep.Gitignores Tests` {
        static let end = "# ========== END CANONICAL =========="

        static func canon(_ kind: Swift.String) -> Swift.String { "# \(kind)\n*.tmp\n\(end)\n" }

        static func repository(_ name: Swift.String, held: Swift.String?, site: Swift.String, stage: Fleet.Application.Stage) async throws -> Swift.String {
            var sha = try await Fleet.Application.Sweep.Push.Test.remote(name, site: site, scratch: "\(stage.root)/scratch")
            let scratch = "\(stage.root)/scratch/\(name)"
            try stage.write("// \(name)\n", to: "scratch/\(name)/Package.swift")
            if let held { try stage.write(held, to: "scratch/\(name)/.gitignore") }
            _ = try await Fleet.Application.Sweep.Push.Test.git(["add", "-A", "-f"], at: scratch)
            _ = try await Fleet.Application.Sweep.Push.Test.git(["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "package"], at: scratch)
            _ = try await Fleet.Application.Sweep.Push.Test.git(["push", "-q", "\(site)/rule-codes/\(name)", "main"], at: scratch)
            sha = try await Fleet.Application.Sweep.Push.Test.git(["rev-parse", "HEAD"], at: scratch)
            return sha
        }

        @Test(.hang)
        func `the canonical part is written, the lines below it stay, and a hand-written or losing file is left`() async throws {
            let stage = try Fleet.Application.Stage()
            let site = "\(stage.root)/site"
            try stage.write(Self.canon("package"), to: "canon/gitignore-package.txt")
            var heads: [Swift.String] = []
            for (name, held) in [
                ("stale", "# old\n\(Self.end)\nown/\n" as Swift.String?),
                ("same", Self.canon("package")),
                ("hand", "own/\n"),
                ("none", nil),
            ] {
                let sha = try await Self.repository(name, held: held, site: site, stage: stage)
                heads.append(#"{"name":"\#(name)","owner":"rule-codes","sha":"\#(sha)"}"#)
            }
            try stage.write("[" + heads.joined(separator: ",") + "]\n", to: "work/heads.json")

            let ended = try await stage.run("sweep", "gitignores", "--site", "file://\(site)", "--run", "https://run")

            #expect(ended.out.contains("gitignore files written: 2"))
            let stale = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/stale", "show", "main:.gitignore"]).out
            #expect(stale == Self.canon("package") + "own/\n")
            let none = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/none", "show", "main:.gitignore"]).out
            #expect(none == Self.canon("package"))
            let hand = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/hand", "show", "main:.gitignore"]).out
            #expect(hand == "own/\n")
            let message = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(site)/rule-codes/stale", "log", "-1", "--format=%B", "main"]).out
            #expect(message.hasPrefix("Write .gitignore again (generated)\n") && message.contains("https://run\n[skip ci]"))
            #expect(try !stage.exists("work/gitignorecheckouts"))
        }

        @Test(.hang)
        func `a canon that would ignore a tracked file is not written`() async throws {
            let stage = try Fleet.Application.Stage()
            let site = "\(stage.root)/site"
            try stage.write("*.swift\n\(Self.end)\n", to: "canon/gitignore-package.txt")
            let sha = try await Self.repository("losing", held: nil, site: site, stage: stage)
            try stage.write(#"[{"name":"losing","owner":"rule-codes","sha":"\#(sha)"}]"# + "\n", to: "work/heads.json")

            let ended = try await stage.run("sweep", "gitignores", "--site", "file://\(site)")

            #expect(ended.out.contains("rule-codes/losing\tleft\t"))
            #expect(ended.out.contains("would ignore 1 tracked files, such as Package.swift"))
            #expect(try await Fleet.Application.Sweep.Push.Test.git(["log", "-1", "--format=%s", "main"], at: "\(site)/rule-codes/losing") == "package")
        }
    }
#endif
