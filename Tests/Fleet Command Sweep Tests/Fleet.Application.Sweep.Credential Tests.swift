#if Command
    import Fleet_Command_Test_Support
    import Command
    import Environment
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    #if canImport(Glibc)
        import Glibc
    #elseif canImport(Darwin)
        import Darwin
    #endif

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Credential {
        @Suite(.instance) struct Test {
            @Test
            func `get on github.com answers rule-codes and rule-works with their owner's variable`() {
                let request = ["protocol=https", "host=github.com", "path=rule-works/census.git"]
                #expect(Fleet.Application.Sweep.Credential.variable(action: "get", request: request) == "MACOS_READ_RULE_WORKS")
                #expect(Fleet.Application.Sweep.Credential.variable(action: "get", request: ["host=github.com", "path=rule-codes/x"]) == "MACOS_READ_RULE_CODES")
            }

            @Test
            func `the action is what git gives after the command, and the help names the two variables`() throws {
                #expect(try Command.parse(Fleet.Application.Sweep.Credential.self, from: ["erase"], initial: .init()).action == "erase")
                for variable in Fleet.Application.Sweep.Credential.variables.values {
                    #expect(Fleet.Application.Sweep.Credential.configuration.discussion.contains(variable))
                }
            }

            @Test
            func `another owner, host or action is not answered`() {
                #expect(Fleet.Application.Sweep.Credential.variable(action: "get", request: ["host=github.com", "path=pointfreeco/x"]) == nil)
                #expect(Fleet.Application.Sweep.Credential.variable(action: "get", request: ["host=example.com", "path=rule-codes/x"]) == nil)
                #expect(Fleet.Application.Sweep.Credential.variable(action: "store", request: ["host=github.com", "path=rule-codes/x"]) == nil)
            }

            #if !os(Windows)
                static func answer(_ action: Swift.String, to request: Swift.String, token: Swift.String) async throws -> Swift.String {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(request, to: "request")
                    let file = "\(stage.root)/request"
                    let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                        [file = file as Swift.String, action = action as Swift.String, token = token as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Environment.write("MACOS_READ_RULE_CODES", to: token)
                            let isRead = dup2(unsafe open(file, O_RDONLY), STDIN_FILENO) == STDIN_FILENO
                            try #require(isRead)
                            var command = Fleet.Application.Sweep.Credential(action: action)
                            try await command.run()
                        }
                    }
                    return Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
                }

                @Test(.hang)
                func `the token is answered to the request that git writes, read up to its empty line`() async throws {
                    let request = "protocol=https\nhost=github.com\npath=rule-codes/json.git\n\nhost=example.com\n"
                    #expect(try await Self.answer("get", to: request, token: "secret") == "username=x-access-token\npassword=secret\n")
                    #expect(try await Self.answer("get", to: request, token: "").isEmpty)
                    #expect(try await Self.answer("erase", to: request, token: "secret").isEmpty)
                }
            #endif
        }
    }
#endif
