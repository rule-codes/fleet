#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Stage Tests` {
        @Test(.hang)
        func `a run that ends with another status than expected says what it printed`() async throws {
            let stage = try Fleet.Application.Stage()
            let said = Mutex(false)
            try await withKnownIssue {
                _ = try await stage.run(["no-such-command"])
            } matching: { issue in
                if issue.comments.contains(where: { $0.rawValue.contains("standard error:\n") && $0.rawValue.contains("Unknown subcommand") }) {
                    said.withLock { $0 = true }
                }
                return true
            }
            #expect(said.withLock { $0 })
        }
    }
#endif
