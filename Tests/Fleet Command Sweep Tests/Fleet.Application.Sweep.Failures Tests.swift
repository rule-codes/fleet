#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Failures {
        @Suite struct Test {
            @Test(arguments: [
                "✘ Test one() recorded an issue at A.swift:3:9", "/w/A.swift:3:9: error: cannot find x", "Fatal error: out of range",
                "✘ Test run with 3 tests in 1 suite failed after 0.1 seconds", "Test Case 'A.b' failed (0.1 seconds)",
                "Executed 12 tests, with 1 failure",
            ])
            func `a line that names a failure`(line: Swift.String) {
                #expect(Fleet.Application.Sweep.Failures.isFailure(line[...]))
            }

            @Test(arguments: ["Test run with 3 tests in 1 suite passed", "Executed 12 tests, with 0 failures", "Test Case 'A.b' passed", "[3/4] Compiling A"])
            func `a line that names none`(line: Swift.String) {
                #expect(!Fleet.Application.Sweep.Failures.isFailure(line[...]))
            }

            @Test
            func `each failing line is kept with the three after it, and at most 200 lines of 400 characters`() {
                #expect(Fleet.Application.Sweep.Failures.lines("a\nFatal error: x\n1\n2\n3\n4\nCrash\n5") == ["Fatal error: x", "1", "2", "3", "Crash", "5"])
                let long = Swift.Array(repeating: "Crash " + Swift.String(repeating: "x", count: 500), count: 300).joined(separator: "\n")
                let lines = Fleet.Application.Sweep.Failures.lines(long)
                #expect(lines.count == 200)
                #expect(lines.allSatisfy { $0.count == 400 })
            }

            @Test
            func `the full failure of a failed test reaches the sweep's log`() {
                let issue = "✘ Test \"A picture\" recorded an issue at A.swift:3:9: " + Swift.String(repeating: "x", count: 900)
                let detail = ["↳ one", "↳ two", "↳ three", "↳ four", "↳ five", "↳ six"]
                let output = (["Compiling A", issue] + detail + ["done", "1", "2", "3", "4"]).joined(separator: "\n")
                let error = Fleet.Application.Coverage.failures(output).joined(separator: "\n")
                let shown = Fleet.Application.Sweep.Reports.shown("kit", output: "", error: error, status: 1)
                #expect(shown?.contains(issue) == true)
                #expect(shown?.contains("↳ six") == true)
            }

            @Test
            func `a coverage run whose tests passed shows nothing in the sweep's log`() {
                let output = "{\"package\":\"kit\",\"state\":\"green\",\"tests passed\":true}"
                #expect(Fleet.Application.Sweep.Reports.shown("kit", output: output, error: "note", status: 0) == nil)
            }

            @Test
            func `a CRLF log is split at each line end, so each failing line is its own line`() {
                let lines = Fleet.Application.Sweep.Failures.lines("a\r\nFatal error: x\r\n1\r\n2\r\n3\r\n4\r\nCrash\r\n5")
                #expect(lines == ["Fatal error: x", "1", "2", "3", "Crash", "5"])
            }

            #if !os(Windows)
                @Test(.hang)
                func `each log at any depth that names a failure is one group, and a named one is shown whole`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("a\nFatal error: x\nb", to: "logs/deep/one.log")
                    try stage.write("all is well", to: "logs/two.log")
                    try stage.write("Fatal error: y", to: "logs/three.txt")
                    let failing = "::group::Failing tests: logs/deep/one.log\nFatal error: x\nb\n::endgroup::\n"
                    #expect(try await stage.run("sweep", "failures", "logs", "none").out == failing + "Logs with failing tests: 1\n")
                    #expect(
                        try await stage.run("sweep", "failures", "--whole", "two three", "logs").out
                            == failing + "::group::logs/three.txt\nFatal error: y\n::endgroup::\n::group::logs/two.log\nall is well\n::endgroup::\nLogs with failing tests: 1\n"
                    )
                    let long = Swift.String(repeating: "x", count: 401)
                    try stage.write(long, to: "long/three")
                    #expect(try await stage.run("sweep", "failures", "--whole", "three", "long").out == "::group::long/three\n\(long.dropLast())\n::endgroup::\nLogs with failing tests: 0\n")
                }

                @Test(.hang)
                func `a log that cannot be read ends with the status 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "mkdir \"$1/logs\" && ln -s none \"$1/logs/a.log\"", "sh", stage.root])
                    try #require(made.code == 0)
                    #expect(try await stage.run("sweep", "failures", "logs", exit: 2).err.hasPrefix("rule codes sweep failures: "))
                }
            #endif
        }
    }
#endif
