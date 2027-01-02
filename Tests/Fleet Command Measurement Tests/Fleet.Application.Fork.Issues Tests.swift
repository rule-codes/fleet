#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang)
    struct `Fleet.Application.Fork.Issues Tests` {
        typealias Issues = Fleet.Application.Fork.Issues

        static let row = Fleet.Application.Fork.Grew.Row(repository: "rule-forks/up-kit", matches: "1.0.0", latest: "1.2.0", upstream: "https://github.com/up/kit")

        static let gap = #"{"kind": "missing", "module": "Kit", "symbol": "Box.value", "group": "", "listed": false, "upstreamDeclaration": "var value: Int"}"#

        static let advisory =
            #"{"ghsa_id": "GHSA-1", "severity": "high", "summary": "a crash", "html_url": "https://github.com/a/1", "vulnerabilities": [{"patched_versions": ">= 1.1.0, 0.9.9"}]}"#

        static let upstream = """
            set -e
            export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
            git init -q -b main "$1"; cd "$1"
            echo 'int a;' > kit.c; echo 'let a = 1' > kit.swift; git add .; git commit -q -m 1; git tag 1.0.0
            echo 'int b;' > kit.c; git commit -q -a -m 2; git tag 1.1.0
            echo 'int a;' > kit.c; echo 'let a = 2' > kit.swift; git commit -q -a -m 3; git tag 1.2.0
            git tag 1.3.0; git tag 0.9.0; git tag latest
            """

        private static func stage(issues: Swift.String = "[]", advisories: Swift.String? = "[\(advisory)]") async throws -> Fleet.Application.Stage {
            let stage = try Fleet.Application.Stage()
            let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", Self.upstream, "sh", "\(stage.root)/kit"])
            #expect(made.code == 0, "\(made.err)")
            try stage.write("[url \"file://\(stage.root)/kit\"]\n\tinsteadOf = https://github.com/up/kit\n", to: "gitconfig")
            try stage.write(issues, to: "answers/issues")
            try stage.write(advisories ?? "", to: "answers/advisories")
            try stage.tool(
                "gh",
                """
                case "$*" in
                  *security-advisories*) \(advisories == nil ? "exit 1" : "cat ../answers/advisories");;
                  *"/issues -f title="*)
                    for last; do :; done; file="${last#body=@}"
                    n=$(ls ../answers | grep -c '^body'); cp "$file" "../answers/body$n"
                    echo '{"html_url": "https://github.com/rule-forks/up-kit/issues/1"}';;
                  *issues*) cat ../answers/issues;;
                esac
                """
            )
            try stage.write("\(row.repository) \(row.matches) \(row.latest) \(row.upstream)\nrule-forks/up-old 2.0.0 1.0.0 \(row.upstream)\n", to: "here/work/grew.txt")
            try stage.write("\(row.repository) \(row.matches) \(row.latest)\n", to: "here/work/compared.txt")
            try stage.write("1.2.0\n", to: "here/work/compared/up-kit")
            try stage.write(
                gap + "\n" + gap.replacing(#""listed": false"#, with: #""listed": true"#) + "\n" + gap.replacing("missing", with: "added") + "\n",
                to: "here/work/surface-up-kit.jsonl"
            )
            return stage
        }

        private static func run(
            _ stage: Fleet.Application.Stage,
            _ options: Swift.String...,
            token: Swift.String = "t",
            exit code: Swift.Int32 = 0
        ) async throws -> Fleet.Application.Stage.Ended {
            try await stage.run(
                ["fork", "issues", "--run", "https://github.com/run/7"] + options,
                exit: code,
                in: "here",
                environment: ["GH_TOKEN": token, "GIT_CONFIG_GLOBAL": "\(stage.root)/gitconfig"]
            )
        }

        @Test func `each tag after the version the fork matches gets one issue, and the newest names the gaps`() async throws {
            let stage = try await Self.stage()
            let old = try await Fleet.Application.Sweep.Lint.run(
                ["sh", "-c", "git init -q --bare \"$1\" && git -C \"$1\" remote add origin https://github.com/up/old", "sh", "\(stage.root)/here/work/tags/up-kit"]
            )
            #expect(old.code == 0, "\(old.err)")
            let ended = try await Self.run(stage)
            #expect(ended.out == Swift.String(repeating: "opened https://github.com/rule-forks/up-kit/issues/1\n", count: 2))
            #expect(
                try stage.text("answers/body0") == """
                    The upstream's tag `1.1.0` is newer than `1.0.0`, the version this fork matches.

                    Security: this version repairs

                    - [GHSA-1](https://github.com/a/1), severity high: a crash

                    C sources: 1 files of C, C++, Objective-C or assembly changed since `1.0.0`, such as `kit.c`.

                    Found by the census workflow, run https://github.com/run/7.

                    """
            )
            #expect(
                try stage.text("answers/body1") == """
                    The upstream's tag `1.2.0` is newer than `1.0.0`, the version this fork matches.

                    Security: no published advisory of the upstream names this version as its repair.

                    C sources: unchanged since `1.0.0`.

                    Public API: `rule codes fork surface --tag 1.2.0` finds 1 declarations of the tag that the fork lacks and census does not list:

                    - missing `Kit.Box.value`: var value: Int

                    Found by the census workflow, run https://github.com/run/7.

                    """
            )
            let titles = try stage.calls.filter { $0.contains(" title=") }
            #expect(titles.first?.contains("title=Upstream 1.1.0 repairs a security fault, and the fork matches 1.0.0 ") == true)
            #expect(titles.last?.contains("title=Upstream 1.2.0 is newer than 1.0.0, which the fork matches ") == true)
            #expect(try stage.exists("here/work/compared/up-kit"))
            #expect(try !stage.exists("here/work/tags/up-kit"))
        }

        @Test func `a tag that has an issue, open or closed, gets no second one`() async throws {
            let stage = try await Self.stage(issues: #"[{"title": "Upstream 1.1.0 is newer"}, {"title": "Upstream 1.2.0 is newer"}]"#)
            let ended = try await Self.run(stage)
            #expect(ended.out == "rule-forks/up-kit has an issue for 1.1.0 already\nrule-forks/up-kit has an issue for 1.2.0 already\n")
        }

        @Test func `without a token the issues go to the summary, and the fork is named again next time`() async throws {
            let stage = try await Self.stage(advisories: nil)
            try stage.write("", to: "here/work/compared.txt")
            try stage.write("before\n", to: "here/summary.md")
            let ended = try await Self.run(stage, "--summary", "summary.md", token: "")
            #expect(ended.out.split(separator: "\n").count { $0.hasPrefix("::warning::GH_TOKEN is not set: no issue opened on rule-forks/up-kit") } == 2)
            let summary = try stage.text("here/summary.md")
            #expect(summary.hasPrefix("before\n### rule-forks/up-kit: Upstream 1.1.0 is newer than 1.0.0, which the fork matches\n"))
            #expect(summary.contains("Security: the upstream's published advisories could not be read. Look at https://github.com/up/kit/security/advisories.\n"))
            #expect(summary.contains("Public API: not compared with this tag; the run says why.\n"))
            #expect(try !stage.exists("here/work/compared/up-kit"))
            #expect(try !stage.calls.contains { $0.contains("/issues?") })
            _ = try await Self.run(stage, "--summary", "new.md", token: "")
            #expect(try stage.text("here/new.md").hasPrefix("### rule-forks/up-kit: Upstream 1.1.0 "))
            let shown = try await stage.run(["fork", "issues"], in: "here", environment: ["GIT_CONFIG_GLOBAL": "\(stage.root)/gitconfig"])
            #expect(shown.out.contains("### rule-forks/up-kit: Upstream 1.2.0 is newer than 1.0.0, which the fork matches\n"))
        }

        @Test func `an upstream that cannot be read still gets the issue of its newest tag`() async throws {
            let stage = try await Self.stage()
            Fleet.Application.Sweep.remove("\(stage.root)/kit")
            Fleet.Application.Sweep.remove("\(stage.root)/here/work/surface-up-kit.jsonl")
            try stage.write("[]", to: "answers/advisories")
            _ = try await Self.run(stage)
            let body = try stage.text("answers/body0")
            #expect(body.hasPrefix("The upstream's tag `1.2.0` is newer than `1.0.0`"))
            #expect(body.contains("\nC sources: could not be compared.\n"))
            #expect(try !stage.exists("answers/body1"))
        }

        @Test func `issues that cannot be read or opened are named with GitHub's answer, and the mark goes`() async throws {
            let stage = try await Self.stage()
            try stage.tool("gh", "echo '{\"message\": \"Issues are disabled\"}'; exit 1")
            let unread = try await Self.run(stage, exit: 2)
            #expect(unread.err.contains("cannot read the issues of rule-forks/up-kit, whose upstream has 1.2.0; are issues switched on there?; GitHub answered: Issues are disabled"))
            #expect(try !stage.exists("here/work/compared/up-kit"))
            try stage.tool("gh", "case \"$*\" in *title=*) exit 1;; *) echo '[]';; esac")
            let unopened = try await Self.run(stage, exit: 2)
            #expect(unopened.err.contains("cannot open the issue for 1.1.0 on rule-forks/up-kit\n"))
            try stage.tool("gh", "case \"$*\" in *title=*) ;; *) echo '[]';; esac")
            let unsaid = try await Self.run(stage)
            #expect(unsaid.out == "opened \nopened \n")
        }

        @Test func `the forks, the marks and the gaps are read where the options say`() async throws {
            let stage = try await Self.stage(advisories: nil)
            try stage.write("", to: "here/work/compared.txt")
            try stage.write("rule-forks/up-kit 1.0.0 1.2.0\n", to: "here/other/compared.txt")
            try stage.write("1.2.0\n", to: "here/other/marks/up-kit")
            try stage.write(Self.gap.replacing("Box.value", with: "Box.other") + "\n", to: "here/other/surface-up-kit.jsonl")
            let ended = try await Self.run(stage, "--compared", "other/compared.txt", "--marks", "other/marks", "--work", "other", token: "")
            #expect(ended.out.contains("- missing `Kit.Box.other`: "))
            #expect(!ended.out.contains("Kit.Box.value"))
            #expect(try !stage.exists("here/other/marks/up-kit"))
            #expect(try stage.exists("here/work/compared/up-kit"))
        }

        @Test func `no line for a fork, or no file, opens nothing`() async throws {
            let stage = try await Self.stage()
            let ended = try await Self.run(stage, "--grew", "missing.txt")
            #expect(ended.out.isEmpty)
            #expect(try stage.calls.isEmpty)
        }

        @Test func `an upstream that is not on GitHub has no advisories to read`() async throws {
            let stage = try await Self.stage()
            var issues = Issues()
            issues.work = "\(stage.root)/work"
            var row = Self.row
            row.upstream = "\(stage.root)/kit"
            let releases = try await issues.releases(of: row)
            #expect(releases.map(\.tag) == ["1.1.0", "1.2.0"])
            #expect(releases.map(\.native) == [["kit.c"], []])
            #expect(releases.allSatisfy { $0.advisories == nil })
        }

        @Test func `an advisory is repaired by exactly the versions it states`() throws {
            let advisory = try #require(Issues.Advisory(JSON.parse(Self.advisory)))
            #expect(advisory.patched == ["1.1.0", "0.9.9"])
            #expect(advisory.isRepaired(by: "v1.1.0"))
            #expect(!advisory.isRepaired(by: "1.1.1"))
            #expect(!advisory.isRepaired(by: "latest"))
            #expect(try Issues.Advisory(JSON.parse("{}")) == nil)
            let unstated = try #require(Issues.Advisory(JSON.parse(#"{"ghsa_id": "G", "summary": "s", "html_url": "u"}"#)))
            #expect(unstated.line == "- [G](u), severity not stated: s\n")
        }

        @Test func `only a gap the README does not list, of a declaration the fork lacks, is new`() throws {
            func gap(_ kind: Swift.String, listed: Swift.Bool) -> JSON { .object([("kind", .string(kind)), ("listed", .bool(listed))]) }
            let gaps = [gap("missing", listed: false), gap("spi", listed: false), gap("different", listed: false), gap("missing", listed: true), gap("spi", listed: true)]
            #expect(Issues.new(gaps) == Swift.Array(gaps.prefix(2)))
        }

        @Test func `a fork without gaps says so, and a gap in an SPI names its group`() throws {
            let release = Issues.Release(tag: "1.2.0", native: [], advisories: [])
            let none = Issues.body(Self.row, release, gaps: [], run: "r")
            #expect(none.contains("\nPublic API: the tag declares nothing that the fork lacks and census does not list.\n"))
            let spi = try JSON.parse(#"{"kind": "spi", "module": "Kit", "symbol": "Box", "group": "Testing", "upstreamDeclaration": "struct Box"}"#)
            #expect(Issues.body(Self.row, release, gaps: [spi], run: "r").contains("- spi `Kit.Box` (SPI Testing): struct Box\n"))
        }
    }
#endif
