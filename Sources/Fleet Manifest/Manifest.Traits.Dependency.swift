#if Command
    extension Manifest.Traits {
        public struct Dependency: Sendable, Equatable {
            public let identity: Swift::String
            public let required: [Requirement]
            public let unneeded: [Swift::String]

            public init(identity: Swift::String, required: [Requirement], unneeded: [Swift::String]) {
                self.identity = identity.lowercased()
                self.required = required
                self.unneeded = unneeded
            }
        }
    }

    extension Manifest.Traits.Dependency {
        public func unmet(_ named: Swift::Set<Swift::String>) -> [Manifest.Traits.Requirement] {
            required.filter { !$0.isMet(by: named) }
        }

        public func repaired(_ named: [Swift::String]) -> [Swift::String] {
            var traits = named.filter { !unneeded.contains($0) }
            for requirement in required where !requirement.isMet(by: Swift::Set(traits)) {
                guard let first = requirement.traits.min() else { continue }
                traits.append(first)
            }
            return traits
        }
    }

    extension Manifest.Traits.Dependency: Swift.Hashable {}
#endif
