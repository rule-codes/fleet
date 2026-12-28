#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    #if !os(Windows)
        @Suite struct `Rule.Roles Tests` {
            @Test
            func `the roles are read from the file that is named`() async throws {
                let stage = try Rule.Application.Stage()
                let text = #"{"roles": [{"role": "pages", "holder": "rule-codes/html"}]}"#
                try stage.write(text, to: "roles.json")
                #expect(try await Rule.Roles.text("\(stage.root)/roles.json") == text)
                #expect(try await Rule.Roles.obtain("\(stage.root)/roles.json") == Rule.Roles(holders: ["pages": .init(owner: "rule-codes", name: "html")]))
                await #expect(throws: Rule.Error.self) { try await Rule.Roles.obtain("\(stage.root)/absent.json") }
            }
        }
    #endif
#endif
