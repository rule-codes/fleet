#if Command
    public import Fleet
    public import Fleet_Policy
    internal import Lint
    internal import Lint_Place
    internal import Tagged

    extension Fleet.Policy {
        public static func acme(identity: Fleet.Identity, instance: Fleet.Instance = .acme) -> Fleet.Policy {
            .init(
                instance: instance,
                bundles: { read in
                    let published = Fleet.Repository.Standing(environment: { read($0) }).published
                    let rules: [Lint.Rule] = [
                        .`temporary name`, .`local package`, .`kept output`, .`sleeping test`, .`standard title`, .`comment in source`,
                    ]
                    return [
                        "rule": rules.map { .enable($0) } + [.enable(.`licence file`(published: published), severity: .error)],
                        "product": [.enable(.`temporary name`, severity: .error), .enable(.`kept output`)],
                    ]
                },
                asked: ["sleeping test"],
                subjects: [
                    .compound: ["compound identifier"],
                    .dependency: ["unimported product"],
                    .emptiness: ["empty target"],
                    .existential: ["existential parameter"],
                    .file: ["bare file name", "extension file naming", "file name nested path", "test file suffix"],
                    .foundation: ["foundation import"],
                    .framework: ["platform framework import"],
                    .lock: ["legacy lock"],
                    .mutex: ["nonstandard lock"],
                    .raw: ["raw concept"],
                    .sleep: ["task sleep"],
                    .type: ["architecture foundation type"],
                    .xctest: ["xctest import"],
                ],
                definitions: [
                    .`temporary name`, .`local package`, .`kept output`, .`sleeping test`, .`standard title`, .`comment in source`,
                    .`licence file`(published: true),
                ],
                words: [.init(meaning: "Make it", word: "`make()`", members: ["build"]), .init(meaning: "Keep it", word: "`keep()`")],
                binary: .init(repository: .init(owner: "acme", name: "tool"), product: .init(_unchecked: "rule")),
                identity: identity,
                rules: ["Sources/Rules"]
            )
        }
    }
#endif
