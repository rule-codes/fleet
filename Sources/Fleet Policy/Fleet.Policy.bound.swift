#if Command
    public import Fleet

    extension Fleet.Policy {
        nonisolated(nonsending) public func bound<Value>(
            _ operation: nonisolated(nonsending) () async throws -> Value
        ) async rethrows -> Value {
            try await Fleet.Instance.$current.withValue(instance) {
                try await Self.$current.withValue(self) { try await operation() }
            }
        }
    }
#endif
