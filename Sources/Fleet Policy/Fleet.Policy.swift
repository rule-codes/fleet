#if Command
    public import Guidance
    public import Lint
    public import Lint_Place
    public import Fleet

    extension Fleet {
        public struct Policy: Sendable {
            public var instance: Fleet.Instance

            public var bundles: Bundles

            public var asked: Swift.Set<Lint.Rule.ID>

            public var subjects: [Subject: Swift.Set<Lint.Rule.ID>]

            public var definitions: [Lint.Definition]

            public var words: [Lint.Word]

            public var binary: Binary

            public var identity: Fleet.Identity

            public var rules: [Swift.String]

            public init(
                instance: Fleet.Instance,
                bundles: @escaping Bundles,
                asked: Swift.Set<Lint.Rule.ID>,
                subjects: [Subject: Swift.Set<Lint.Rule.ID>],
                definitions: [Lint.Definition],
                words: [Lint.Word],
                binary: Binary,
                identity: Fleet.Identity,
                rules: [Swift.String]
            ) {
                self.instance = instance
                self.bundles = bundles
                self.asked = asked
                self.subjects = subjects
                self.definitions = definitions
                self.words = words
                self.binary = binary
                self.identity = identity
                self.rules = rules
            }
        }
    }

    extension Fleet.Policy {
        public typealias Bundles =
            @Sendable (_ environment: @escaping @Sendable (Swift.String) -> Swift.String?) -> [Lint.Rule.Bundle.Baked: [Lint.Rule.Configuration]]
    }
#endif
