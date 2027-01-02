#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Source
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    #if !os(Windows)
        @Suite(.tested) struct `Fleet.Source.Application.Executable Tests` {
            typealias Executable = Fleet::Fleet.Source.Application.Executable

            static func refusal(_ command: Swift.String?, _ search: Swift.String?) throws -> Swift.String {
                let error = #expect(throws: Fleet.Error.self) { try Executable.path(of: command, in: search) }
                return "\(try #require(error))"
            }

            @Test
            func `a command with a folder is that file, with its links followed`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("", to: "tool/rule")
                #expect(try await Fleet.Application.Sweep.Lint.run(["ln", "-s", "tool/rule", "\(stage.root)/linked"]).code == 0)
                #expect("\(try Executable.path(of: "\(stage.root)/linked", in: nil))" == "\(stage.root)/tool/rule")
            }

            @Test
            func `a bare command is the first file of its name in PATH, and a folder of that name is none`() throws {
                let stage = try Fleet.Application.Stage()
                for file in ["folder/rule/file", "first/rule", "second/rule"] { try stage.write("", to: "\(file)") }
                let search = ["none", "folder", "first", "second"].map { "\(stage.root)/\($0)" }.joined(separator: ":")
                #expect("\(try Executable.path(of: "rule", in: search))" == "\(stage.root)/first/rule")
                #expect(try Self.refusal("other", search).contains("cannot resolve the running rule executable named other through PATH"))
            }

            @Test(.hang)
            func `an empty folder in PATH is the working folder, as a shell reads it`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("", to: "rule")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root, in: "\(root)")
                        #expect("\(try Executable.path(of: "rule", in: ":"))" == "\(root)/rule")
                    }
                }
            }

            @Test
            func `the running executable is the file this process was started from`() throws {
                let path = "\(try Executable.path())"
                #expect(path.hasPrefix("/") && !path.hasSuffix("/"))
                #expect("\(try Executable.running())".contains(path))
            }

            @Test
            func `no command, no PATH, a file that is absent and one that is no regular file each say so`() throws {
                #expect(try Self.refusal(nil, "/bin").contains("has no command path"))
                #expect(try Self.refusal("", "/bin").contains("has no command path"))
                #expect(try Self.refusal("rule", nil).contains("PATH is not available"))
                #expect(try Self.refusal("/no/such/rule", "/bin").contains("cannot resolve the rule executable /no/such/rule"))
                #expect(try Self.refusal("/", "/bin").contains("is not a regular file"))
            }
        }
    #endif
#endif
