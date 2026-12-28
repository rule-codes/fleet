#if Command && !os(macOS)
    import Rule
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Fork.frameworks Tests` {
        @Test(.hang)
        func `only macOS needs variables to find the testing frameworks`() async throws {
            #expect(try await Rule.Application.Fork.frameworks(until: .now).isEmpty)
        }
    }
#endif
