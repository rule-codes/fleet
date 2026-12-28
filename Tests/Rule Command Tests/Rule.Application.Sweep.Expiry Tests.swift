#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Sweep.Expiry {
        @Suite struct Test {
            @Test
            func `a token warns from 30 days before its day and fails from that day on`() {
                #expect(Rule.Application.Sweep.Expiry.verdict(expires: 100, today: 69) == .valid(left: 31))
                #expect(Rule.Application.Sweep.Expiry.verdict(expires: 100, today: 70) == .expiring(left: 30))
                #expect(Rule.Application.Sweep.Expiry.verdict(expires: 100, today: 99) == .expiring(left: 1))
                #expect(Rule.Application.Sweep.Expiry.verdict(expires: 100, today: 100) == .expired)
                #expect(Rule.Application.Sweep.Expiry.verdict(expires: 100, today: 140) == .expired)
            }

            #if !os(Windows)
                static func run(
                    _ stage: Rule.Application.Stage,
                    expires: Swift.String,
                    summary: Swift.String = "",
                    exit code: Swift.Int32 = 0
                ) async throws -> Rule.Application.Stage.Ended {
                    try await stage.run("sweep", "expiry", "--secret", "TOKEN", "--expires", expires, exit: code, environment: ["GITHUB_STEP_SUMMARY": summary])
                }

                @Test(.timeLimit(.minutes(5)))
                func `the day is held against GitHub's, and a warning or an error also goes to the summary`() async throws {
                    let stage = try Rule.Application.Stage()
                    try stage.write("HTTP/2.0 200 OK\r\nDate: Mon, 02 Mar 2026 23:59:59 GMT\r\n\r\n{}", to: "answer")
                    try stage.tool("gh", "cat '\(stage.root)/answer'")
                    #expect(try await Self.run(stage, expires: "2026-04-02", summary: "s.md").out == "The secret TOKEN expires on 2026-04-02, in 31 days\n")
                    #expect(try !stage.exists("s.md"))
                    #expect(try await Self.run(stage, expires: "2026-04-01", summary: "s.md").out == "::warning::The secret TOKEN expires on 2026-04-01, in 30 days: renew it\n")
                    #expect(try await Self.run(stage, expires: "2026-03-02", summary: "s.md", exit: 1).out == "::error::The secret TOKEN expired on 2026-03-02: renew it\n")
                    #expect(try stage.text("s.md") == "The secret TOKEN expires on 2026-04-01, in 30 days: renew it.\nThe secret TOKEN expired on 2026-03-02: renew it.\n")
                    #expect(try await Self.run(stage, expires: "2026-03-03").out == "::warning::The secret TOKEN expires on 2026-03-03, in 1 days: renew it\n")
                }

                @Test(.timeLimit(.minutes(5)))
                func `a day or a clock that cannot be read ends with the status 2`() async throws {
                    let stage = try Rule.Application.Stage()
                    try stage.tool("gh", "exit 1")
                    #expect(try await Self.run(stage, expires: "2026-04-02", exit: 2).err == "rule codes sweep expiry: GitHub's clock could not be read\n")
                    #expect(try await Self.run(stage, expires: "soon", exit: 2).err == "rule codes sweep expiry: --secret and --expires YYYY-MM-DD are needed\n")
                    #expect(try await stage.run("sweep", "expiry", "--expires", "2026-04-02", exit: 2).err == "rule codes sweep expiry: --secret and --expires YYYY-MM-DD are needed\n")
                }
            #endif
        }
    }
#endif
