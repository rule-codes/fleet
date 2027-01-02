#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Alarm {
        @Suite(.instance, .hang) struct Test {
            static let title = "The linux check of the sweep does not measure"

            static let issues = """
                [{"title": "another", "number": 3, "body": ""},
                 {"title": "\(title)", "number": 7, "body": "text\\n\\nNot measured since: 2026-01-02T03:04:05Z\\n\\nLast run"}]
                """

            static func stage(answering issues: Swift.String) throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(issues, to: "issues.json")
                try stage.tool("gh", "case \"$*\" in *state=open*) cat '\(stage.root)/issues.json';; *) printf '%s' \"$*\" > '\(stage.root)/last';; esac")
                return stage
            }

            static func run(
                _ stage: Fleet.Application.Stage,
                _ options: Swift.String...,
                exit code: Swift.Int32 = 0,
                token: Swift.String = "t"
            ) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["sweep", "alarm", "--check", "linux", "--run", "https://r/1"] + options, exit: code, environment: ["GH_TOKEN": token])
            }

            @Test
            func `a check that does not measure gets one issue, and the open one keeps the time since when`() async throws {
                let stage = try Self.stage(answering: "[]")
                let opened = try await Self.run(stage, "--reason", "no runner")
                #expect(opened.out == "opened an issue in rule-codes/.github: \(Self.title)\n")
                let text = try stage.text("last")
                #expect(text.hasPrefix("api repos/rule-codes/.github/issues -f title=\(Self.title) -f body=The linux check"))
                #expect(text.contains("Last run that did not measure: https://r/1\n\nReason: no runner\n"))
                let since = try #require(text.split(separator: "\n").first { $0.hasPrefix("Not measured since: ") }?.dropFirst("Not measured since: ".count))
                #expect(try #require(Fleet.Application.Sweep.Claim.seconds(Swift.String(since))) > 1_797_755_640)

                try stage.write(Self.issues, to: "issues.json")
                #expect(try await Self.run(stage, "--repository", "o/n").out == "updated o/n#7\n")
                let updated = try stage.text("last")
                #expect(updated.hasPrefix("api -X PATCH repos/o/n/issues/7 -f body=The linux check"))
                #expect(updated.contains("Not measured since: 2026-01-02T03:04:05Z\n"))
            }

            @Test
            func `a check that measures again closes its open issue with a comment, and does nothing where none is open`() async throws {
                let stage = try Self.stage(answering: Self.issues)
                #expect(try await Self.run(stage, "--measured").out == "closed rule-codes/.github#7\n")
                #expect(
                    try stage.calls.dropFirst() == [
                        "gh api repos/rule-codes/.github/issues/7/comments -f body=This run measured again: https://r/1",
                        "gh api -X PATCH repos/rule-codes/.github/issues/7 -f state=closed -f state_reason=completed",
                    ]
                )
                #expect(try await Self.run(stage, "--measured", "--machine").out.isEmpty)
                #expect(try stage.calls.count == 4)
            }

            @Test
            func `the issue is looked for on every page of a hundred, and no further than the page that holds it`() async throws {
                let stage = try Self.stage(answering: "")
                let full = Swift.Array(repeating: #"{"title": "another", "number": 1, "body": ""}"#, count: 99).joined(separator: ",")
                try stage.write("[\(full), {\"title\": \"other\"}]", to: "page1")
                try stage.write("[\(full), {\"title\": \"\(Self.title)\", \"number\": 9, \"body\": \"\"}]", to: "page2")
                try stage.tool("gh", "case \"$*\" in *state=open*) cat \"\(stage.root)/page${2##*=}\";; esac")
                #expect(try await Self.run(stage).out == "updated rule-codes/.github#9\n")
                let pages = try stage.calls.filter { $0.contains("state=open") }
                #expect(pages == (1...2).map { "gh api repos/rule-codes/.github/issues?state=open&per_page=100&page=\($0)" })
            }

            @Test
            func `an alarm that no issue can hold is written to the summary, behind what stands there`() async throws {
                let stage = try Self.stage(answering: "[]")
                try stage.write("before\n", to: "summary.md")
                let ended = try await Self.run(stage, "--summary", "summary.md", "--reason", "why", exit: 1, token: "")
                #expect(ended.out.hasPrefix("::warning::no issue in rule-codes/.github for the linux check: "))
                #expect(ended.out.contains("GH_TOKEN is not set"))
                #expect(try stage.text("summary.md").hasPrefix("before\n### \(Self.title)\n\nThe linux check"))
                #expect(try stage.text("summary.md").hasSuffix("Reason: why\n"))
                #expect(try stage.calls.isEmpty)
                _ = try await Self.run(stage, "--summary", "new.md", exit: 1, token: "")
                #expect(try stage.text("new.md").hasPrefix("### \(Self.title)\n"))
                #expect(try await Self.run(stage, exit: 1, token: "").out.contains("### \(Self.title)\n"))
                #expect(try await Self.run(stage, "--summary", ".", exit: 1, token: "").err.hasPrefix("rule codes sweep alarm: "))
                #expect(try await Self.run(stage, "--measured", token: "").out.hasPrefix("::warning::no issue in "))
            }

            @Test
            func `an answer of GitHub that is refused or cannot be read is named`() async throws {
                let stage = try Self.stage(answering: "no list")
                #expect(try await Self.run(stage, exit: 1).out.contains("the issues of rule-codes/.github cannot be read"))
                try stage.write("{}", to: "issues.json")
                #expect(try await Self.run(stage, exit: 1).out.contains("the issues of rule-codes/.github cannot be read"))
                try stage.tool("gh", "case \"$*\" in *state=open*) echo '[]'; exit 1;; esac")
                #expect(try await Self.run(stage, exit: 1).out.contains("the issues of rule-codes/.github cannot be read"))
                try stage.tool("gh", "case \"$*\" in *state=open*) echo '[]';; *) exit 1;; esac")
                #expect(try await Self.run(stage, exit: 1).out.contains("gh api repos/rule-codes/.github/issues -f failed"))
            }

            @Test
            func `an alarm without a token in the environment is written out, and a time no calendar holds is unknown`() async throws {
                let stage = try Fleet.Application.Stage()
                let ended = try await stage.run("sweep", "alarm", "--check", "linux", "--run", "https://r/1", exit: 1)
                #expect(ended.out.contains("GH_TOKEN is not set"))
                #expect(Fleet.Application.Sweep.Alarm.time(at: 0) == "1970-01-01T00:00:00Z")
                #expect(Fleet.Application.Sweep.Alarm.time(at: .max) == "an unknown time")
            }

            @Test
            func `an alarm that names no check or no run is refused`() async throws {
                let stage = try Fleet.Application.Stage()
                for options in [["--check", "linux"], ["--run", "https://r/1"]] {
                    #expect(try await stage.run(["sweep", "alarm"] + options, exit: 2).err == "rule codes sweep alarm: --check and --run are needed\n")
                }
            }
        }
    }
#endif
