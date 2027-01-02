package import Fleet
package import Testing

extension Fleet.Instance {
    package struct Bound: TestTrait, SuiteTrait, TestScoping {
        package let instance: Fleet.Instance

        package func provideScope(
            for test: Test,
            testCase: Test.Case?,
            performing function: @Sendable @concurrent () async throws -> Void
        ) async throws {
            try await Fleet.Instance.$current.withValue(instance) { try await function() }
        }
    }
}

extension Trait where Self == Fleet.Instance.Bound {
    package static var instance: Self { .init(instance: .tested) }
}
