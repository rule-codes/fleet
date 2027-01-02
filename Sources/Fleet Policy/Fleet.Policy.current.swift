#if Command
    public import Fleet
    internal import Tagged

    extension Fleet.Policy {
        @TaskLocal public static var current: Fleet.Policy = .empty

        public static var empty: Fleet.Policy {
            .init(
                instance: .init(),
                bundles: { _ in [:] },
                asked: [],
                subjects: [:],
                definitions: [],
                words: [],
                binary: .init(repository: .init(owner: "", name: ""), product: .init(_unchecked: "")),
                identity: .init(),
                rules: []
            )
        }
    }
#endif
