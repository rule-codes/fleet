#if Command && !os(macOS)
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Fork.frameworks Tests` {
        @Test(.hang)
        func `only macOS needs variables to find the testing frameworks`() async throws {
            #expect(try await Fleet.Application.Fork.frameworks(until: .now).isEmpty)
        }
    }
#endif
