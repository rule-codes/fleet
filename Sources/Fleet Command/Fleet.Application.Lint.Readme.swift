#if Command
    package import File_System
    package import Git
    package import Git_Client
    package import Fleet
    import Fleet_Readme

    extension Fleet.Application.Lint {
        package struct Readme: Sendable, Equatable {
            package var failing: [Swift.String] = []
            package var said: [Swift.String] = []

            package init(failing: [Swift.String] = [], said: [Swift.String] = []) {
                self.failing = failing
                self.said = said
            }
        }
    }

    extension Fleet.Application.Lint.Readme {
        private static let name = "README.md"

        package static func measure(
            at root: File.Path,
            origin: Fleet::Fleet.Repository.Slug,
            base: Git.Object.ID,
            fix: Swift.Bool,
            git: Git.Client,
            inventory: () async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Inventory
        ) async throws(Fleet::Fleet.Error) -> Self {
            let what = "cannot compare README.md of the Git checkout at \(root) with origin/main"
            guard let file = Git.Path(rawValue: name) else { return .init() }
            let (top, upstream, committed, left) = try Fleet::Fleet.Error.measuring(what) { () throws(Git.Client.Error) in
                let upstream = try git.head("refs/remotes/origin/main", at: root)
                let head = try git.head(at: root)
                return (
                    try git.top(at: root),
                    try git.contents(of: file, at: upstream, in: root),
                    try git.contents(of: file, at: head, in: root),
                    try git.contents(of: file, at: base, in: root)
                )
            }
            guard Fleet.Application.Lint.folder(of: "\(root)", in: top).isEmpty else { return .init() }
            let path = try Fleet.Application.Compose.path("\(root)/\(name)")
            let working = File(path).stat.isFile ? try Fleet.Application.Rename.text(at: path) : nil
            func text(_ bytes: [Swift.UInt8]?) -> Swift.String? { bytes.map { Swift.String(decoding: $0, as: Swift.UTF8.self) } }
            let (source, head, before) = (text(upstream), text(committed), text(left))
            guard [working, head].contains(where: { $0 != source && $0 != before }) else { return .init() }
            let held = try await inventory()
            let (repository, _) = try Fleet::Fleet.Repository.present(origin, in: held)
            guard let row = held["\(repository)"], row.swept else { return .init() }
            let fork = repository.owner.description == Fleet.forks
            if !fork, !Fleet::Fleet.Readme.handwritten(in: source).isEmpty { return .init() }
            let original = fork ? row.upstream.flatMap { Fleet::Fleet.Repository.Slug(remote: $0) } : nil
            if fork, original == nil { return .init() }
            func rewritten(_ text: Swift.String?) -> Swift.Bool {
                text != before && Fleet::Fleet.Readme.rewritten(text, from: source, upstream: original)
            }
            var result = Self()
            var now = working
            if fix, rewritten(now) {
                now = Fleet::Fleet.Readme.restored(now, from: source, upstream: original)
                if let now {
                    try Fleet.Application.Rename.write(now, to: path)
                } else {
                    do {
                        try File(path).delete()
                    } catch {
                        throw .repository("cannot remove \(path): \(error)")
                    }
                }
                result.said.append("fixed: \(name): put back as origin/main has it")
            }
            let told =
                "\(name):1: error: [generated readme] "
                + (fork
                    ? "the sweep writes the title, the opening, the licence section and the items under \"What differs\" of this file "
                        + "(`rule codes sweep readmes`) and no session commits a change to them; state their facts where they come from "
                        + "(the differences with census_state); the rest of the file is yours to change"
                    : "the sweep writes this file (`rule codes sweep readmes`) and no session commits it; "
                        + "state its facts where they come from (the description, what is left out and later documents with census_state, "
                        + "third-party notices in NOTICE.md)")
            if rewritten(now) {
                result.failing.append("\(told). `rule codes lint --changed --fix` puts back the file of origin/main")
            } else if rewritten(head) {
                result.failing.append("\(told). The commits not yet pushed still change it: commit the file as origin/main has it")
            }
            return result
        }
    }
#endif
