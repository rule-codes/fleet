#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Within {
        @Suite struct Test {
            @Test
            func `the program gets its variables and mounts, and not the host's network`() {
                let within = Fleet.Application.Sweep.Within(image: "swift:6.4", packages: ["gh"], environment: ["GH_TOKEN"], mounts: ["cache:/root/.cache"])
                let command = within.container.docker(folder: "/w", program: "/w/out/census", owner: "1:2", arguments: ["read", "--jobs", "4"])
                #expect(command.prefix(5) == ["docker", "run", "--rm", "-e", "GH_TOKEN"])
                #expect(!command.contains("--network"))
                #expect(command.contains("/w/cache:/root/.cache"))
                #expect(command.suffix(4) == ["/w/out/census", "read", "--jobs", "4"])
                #expect(command.contains { $0.contains("install -y -qq libsqlite3-dev curl gh ") })
            }

            #if !os(Windows)
                @Test(.hang)
                func `the command pulls the image, runs the program in it and exits as the program did`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("docker", "[ \"$1\" = run ] && exit 7")
                    try stage.write("", to: "tool")
                    let ended = try await stage.run(
                        ["sweep", "within", "--image", "swift:6.4", "--package", "gh", "--environment", "GH_TOKEN", "--mount", "cache:/c", "--", "tool", "a", "b"],
                        exit: 7
                    )
                    #expect(ended.err.isEmpty)
                    let calls = try stage.calls
                    #expect(calls.first == "docker pull -q swift:6.4")
                    #expect(calls.contains { $0.hasPrefix("docker run --rm -e GH_TOKEN -v \(stage.root):\(stage.root) -w \(stage.root) -v \(stage.root)/cache:/c -e CI=true swift:6.4 bash -ec ") })
                    #expect(calls.contains { $0.contains("install -y -qq libsqlite3-dev curl gh > /dev/null") })
                    #expect(try stage.exists("cache"))
                    #expect(calls.last?.hasSuffix(" \(stage.root)/tool a b") == true)
                }

                @Test(.hang)
                func `without an image or without a program nothing runs`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("docker", "exit 0")
                    let refused = "rule codes sweep within: \(Fleet.Error.configuration("--image and a program are needed"))\n"
                    #expect(try await stage.run("sweep", "within", "--", "tool", exit: 2).err == refused)
                    #expect(try await stage.run("sweep", "within", "--image", "swift:6.4", exit: 2).err == refused)
                    #expect(try stage.calls.isEmpty)
                }
            #endif
        }
    }
#endif
