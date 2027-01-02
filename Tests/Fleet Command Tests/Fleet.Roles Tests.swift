#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    #if !os(Windows)
        @Suite(.instance) struct `Fleet.Roles Tests` {
            @Test
            func `the roles are read from the file that is named`() async throws {
                let stage = try Fleet.Application.Stage()
                let text = #"{"roles": [{"role": "pages", "holder": "rule-codes/html"}]}"#
                try stage.write(text, to: "roles.json")
                #expect(try await Fleet.Roles.text("\(stage.root)/roles.json") == text)
                #expect(try await Fleet.Roles.obtain("\(stage.root)/roles.json") == Fleet.Roles(holders: ["pages": .init(owner: "rule-codes", name: "html")]))
                await #expect(throws: Fleet.Error.self) { try await Fleet.Roles.obtain("\(stage.root)/absent.json") }
            }
        }
    #endif
#endif
