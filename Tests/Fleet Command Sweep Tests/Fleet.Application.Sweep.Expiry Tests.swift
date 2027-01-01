#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Expiry {
        @Suite struct Test {
            static func day(_ number: Swift.Int) -> Swift.Int { number * 86_400 }

            @Test
            func `a day begins at midnight, before 1970 too, and the farthest days are apart`() {
                #expect([-86_401, -86_400, -1, 0, 86_399, 86_400].map(Fleet.Application.Sweep.Expiry.day) == [-2, -1, -1, 0, 0, 1])
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: .min, now: .max) == .expired)
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: .max, now: .min) == .valid(left: 213_503_982_334_601))
            }

            @Test
            func `a token warns from 30 days before its day and fails from that day on`() {
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: Self.day(100), now: Self.day(69)) == .valid(left: 31))
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: Self.day(100), now: Self.day(70)) == .expiring(left: 30))
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: Self.day(100), now: Self.day(99)) == .expiring(left: 1))
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: Self.day(100), now: Self.day(100)) == .expired)
                #expect(Fleet.Application.Sweep.Expiry.verdict(expires: Self.day(100), now: Self.day(140)) == .expired)
            }

            #if !os(Windows)
                static func run(
                    _ stage: Fleet.Application.Stage,
                    expires: Swift.String,
                    summary: Swift.String = "",
                    exit code: Swift.Int32 = 0
                ) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run("sweep", "expiry", "--secret", "TOKEN", "--expires", expires, exit: code, environment: ["GITHUB_STEP_SUMMARY": summary])
                }

                @Test(.hang)
                func `the day is held against GitHub's, and a warning or an error also goes to the summary`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("HTTP/2.0 200 OK\r\nDate: Mon, 02 Mar 2026 23:59:59 GMT\r\n\r\n{}", to: "answer")
                    try stage.tool("gh", "cat '\(stage.root)/answer'")
                    #expect(try await Self.run(stage, expires: "2026-04-02", summary: "s.md").out == "The secret TOKEN expires on 2026-04-02, in 31 days\n")
                    #expect(try !stage.exists("s.md"))
                    #expect(try await Self.run(stage, expires: "2026-04-01", summary: "s.md").out == "::warning::The secret TOKEN expires on 2026-04-01, in 30 days: renew it\n")
                    #expect(try await Self.run(stage, expires: "2026-03-02", summary: "s.md", exit: 1).out == "::error::The secret TOKEN expired on 2026-03-02: renew it\n")
                    #expect(try stage.text("s.md") == "The secret TOKEN expires on 2026-04-01, in 30 days: renew it.\nThe secret TOKEN expired on 2026-03-02: renew it.\n")
                    #expect(try await Self.run(stage, expires: "2026-03-03").out == "::warning::The secret TOKEN expires on 2026-03-03, in 1 days: renew it\n")
                }

                @Test(.hang)
                func `a day or a clock that cannot be read ends with the status 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", "exit 1")
                    #expect(try await Self.run(stage, expires: "2026-04-02", exit: 2).err == "rule codes sweep expiry: GitHub's clock could not be read\n")
                    #expect(try await Self.run(stage, expires: "soon", exit: 2).err == "rule codes sweep expiry: --secret and --expires YYYY-MM-DD are needed\n")
                    #expect(try await stage.run("sweep", "expiry", "--expires", "2026-04-02", exit: 2).err == "rule codes sweep expiry: --secret and --expires YYYY-MM-DD are needed\n")
                }
            #endif
        }
    }
#endif
