#if Command
    public import Fleet
    public import Fleet_Policy
    public import Testing

    extension Fleet.Policy {
        public struct Bound: TestTrait, SuiteTrait, TestScoping {
            public let policy: Fleet.Policy

            public init(_ policy: Fleet.Policy) {
                self.policy = policy
            }

            public func provideScope(
                for test: Test,
                testCase: Test.Case?,
                performing function: @Sendable @concurrent () async throws -> Void
            ) async throws {
                try await Fleet.Policy.$current.withValue(policy) { try await function() }
            }
        }
    }
#endif
