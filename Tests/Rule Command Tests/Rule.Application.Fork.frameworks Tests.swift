#if Command && !os(macOS)
    import Rule
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Fork.frameworks Tests` {
        @Test(.timeLimit(.minutes(1)))
        func `only macOS needs variables to find the testing frameworks`() async throws {
            #expect(try await Rule.Application.Fork.frameworks(until: .now).isEmpty)
        }
    }
#endif
