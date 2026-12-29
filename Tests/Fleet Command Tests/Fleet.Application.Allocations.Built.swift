#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Allocations {
        struct Built: SuiteTrait, TestScoping {
            @TaskLocal static var directory: Swift.String?

            let at: Swift.String

            @concurrent
            func provideScope(
                for test: Test,
                testCase: Test.Case?,
                performing function: @concurrent @Sendable () async throws -> Swift.Void
            ) async throws {
                defer { Fleet.Application.Sweep.remove(at) }
                try await Self.$directory.withValue(at) { try await function() }
            }
        }
    }
#endif
