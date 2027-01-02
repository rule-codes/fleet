#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Last {
        @Suite(.instance, .hang) struct Test {
            @Test
            func `the state of the last sweep is written as the branch holds it, from the repository that is named`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("gh", "echo '{\"a\": 1}'")
                #expect(try await stage.run("sweep", "last", "--platform", "linux").out.isEmpty)
                #expect(try stage.text("work/last.json") == "{\"a\": 1}\n")
                _ = try await stage.run("sweep", "last", "--platform", "linux", "--into", "x.json", environment: ["GITHUB_REPOSITORY": "e/f"])
                #expect(try stage.text("x.json") == "{\"a\": 1}\n")
                _ = try await stage.run("sweep", "last", "--platform", "macos", "--repository", "o/n", environment: ["GITHUB_REPOSITORY": "e/f"])
                #expect(
                    try stage.calls
                        == ["rule-codes/.github linux", "e/f linux", "o/n macos"].map { asked in
                            let words = asked.split(separator: " ")
                            return "gh api -H Accept: application/vnd.github.raw repos/\(words[0])/contents/state/\(words[1]).json?ref=sweeps"
                        }
                )
            }

            @Test
            func `a state that cannot be read is an empty one, and one that cannot be written ends with the status 2`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("gh", "echo 'no such file' >&2; exit 1")
                #expect(try await stage.run("sweep", "last", "--platform", "linux").err == "state/linux.json of rule-codes/.github cannot be read; the last sweep is {}: gh failed: no such file\n\n")
                #expect(try stage.text("work/last.json") == "{}\n")
                #expect(try await stage.run("sweep", "last", "--platform", "linux", "--into", ".", exit: 2).err.contains("rule codes sweep last: "))
                #expect(try await stage.run("sweep", "last", exit: 2).err == "rule codes sweep last: --platform names no platform\n")
            }
        }
    }
#endif
