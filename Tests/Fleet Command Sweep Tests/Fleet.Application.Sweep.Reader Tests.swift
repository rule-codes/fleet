#if Command
    import Fleet_Command_Test_Support
    import Command
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Reader {
        @Suite(.hang) struct Test {
            static let versions = ["d": 21, "c": 21, "b": 20, "a": 20]

            @Test
            func `each option is taken under its name`() throws {
                let options = ["--commit", "c", "--repository", "r", "--file", "f", "--site", "s"]
                let command = try Command.parse(Fleet.Application.Sweep.Reader.self, from: options, initial: .init())
                #expect([command.commit, command.repository, command.file, command.site] == ["c", "r", "f", "s"])
            }

            @Test
            func `the version is read from the reader's source and from the server's answer`() {
                #expect(Fleet.Application.Sweep.Reader.version(in: "extension A {\n    public static let version: Version = 21\n}") == 21)
                #expect(Fleet.Application.Sweep.Reader.version(in: "enum A {}") == nil)
                #expect(Fleet.Application.Sweep.Reader.stored(in: "{\"reader\":20,\"owners\":[]}") == 20)
                #expect(Fleet.Application.Sweep.Reader.stored(in: "<html>") == nil)
            }

            @Test(arguments: [(20, "b"), (21, "d"), (19, "d"), (nil, "d")] as [(Swift.Int?, Swift.String)])
            func `the newest commit of the stored version is chosen, else the head`(stored: Swift.Int?, commit: Swift.String) async throws {
                let chosen = try await Fleet.Application.Sweep.Reader.chosen(of: ["d", "c", "b", "a"], stored: stored) { Self.versions[$0] }
                #expect(chosen == commit)
            }

            @Test
            func `a repository without commits gives none`() async throws {
                #expect(try await Fleet.Application.Sweep.Reader.chosen(of: [], stored: 20) { _ in nil } == nil)
            }

            #if !os(Windows)
                @Test
                func `the newest commit whose reader the server accepts is chosen, and the clone does not stay`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("let version: Version = 20\n", to: "origin/o/n/file")
                    let old = try await stage.repository("origin/o/n")
                    try stage.write("let version: Version = 21\n", to: "origin/o/n/file")
                    let new = try await stage.repository("origin/o/n")
                    try stage.tool("curl", "echo '{\"reader\": 20}'")
                    let options = ["sweep", "reader", "--repository", "o/n", "--file", "file"]
                    #expect(try await stage.run(options, environment: stage.redirected).out == "sha=\(old)\n")
                    #expect(try stage.calls == ["curl --silent --fail --max-time 60 https://rule.codes/hooks/census"])
                    #expect(try Fleet.Application.Sweep.Graph.entries(of: stage.root).allSatisfy { !$0.hasPrefix("tmp.") })
                    #expect(try await stage.run(["sweep", "reader", "--repository", "o/n", "--file", "none"], environment: stage.redirected).out == "sha=\(new)\n")
                    try stage.tool("curl", "echo '{\"reader\": 20}'; exit 22")
                    #expect(try await stage.run(options, environment: stage.redirected).out == "sha=\(new)\n")
                    #expect(try await stage.run(options + ["--commit", "abc"]).out == "sha=abc\n")
                }

                @Test
                func `a repository that cannot be read, or holds no commit, ends with the status 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let none = try await stage.run("sweep", "reader", "--repository", "o/none", exit: 2, environment: stage.redirected)
                    #expect(none.err.hasPrefix("rule codes sweep reader: git clone --quiet ended with 128: "))
                    try stage.tool("curl", "exit 1")
                    try stage.tool("git", "exit 0")
                    #expect(try await stage.run("sweep", "reader", "--repository", "o/n", exit: 2).err == "rule codes sweep reader: o/n has no commit\n")
                }
            #endif
        }
    }
#endif
