#if Command
    import Async_Fanout
    package import File_System
    package import Git
    package import Git_Client
    package import Fleet
    import Fleet_Compare

    extension Fleet.Application.Lint {
        package struct Lower: Sendable, Equatable {
            package var notes: [Swift.String] = []
            package var said: [Swift.String] = []
        }
    }

    extension Fleet.Application.Lint.Lower {
        static var subject: Swift.String { "rule codes lint: compare with lower packages" }

        package static func measure(
            at root: File.Path,
            git: Git.Client,
            fetch: @escaping @Sendable (Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String
        ) async -> Self {
            do throws(Fleet::Fleet.Error) {
                return try await compare(at: root, git: git, fetch: fetch)
            } catch {
                return Self(said: ["\(subject): nothing was compared: \(error)"])
            }
        }

        package static func read(_ location: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let answer = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                try Fleet::Fleet.Inventory.attempt(location)
            }
            guard let text = answer.text else { throw .unmeasured("census did not answer: \(answer.said)") }
            return text
        }

        private static func compare(
            at given: File.Path,
            git: Git.Client,
            fetch: @escaping @Sendable (Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String
        ) async throws(Fleet::Fleet.Error) -> Self {
            let root = try Fleet.Application.Compose.canonical(given)
            let added = try added(at: root, git: git).filter { _, declaration in
                declaration.words.count >= Fleet::Fleet.Compare.Candidates.words && declaration.length >= Fleet::Fleet.Compare.Declaration.lines
            }
            guard !added.isEmpty else { return Self() }
            guard let resolved = text(of: "Package.resolved", in: root) else {
                throw .unmeasured("there is no Package.resolved, so the packages this one takes are not known; resolve it")
            }
            let pins = try Fleet::Fleet.Compare.Pins(json: resolved)
            let answers = try await answers(
                at: Swift.Set(added.map { Fleet::Fleet.Compare.Answer.location(of: $0.declaration.words) }).sorted(),
                fetch: fetch
            )
            var stale: [Fleet::Fleet.Repository.Slug: Swift.Bool] = [:]
            var symbols: [Fleet::Fleet.Repository.Slug: Swift.Set<Swift.String>] = [:]
            var result = Self()
            var candidates: [Fleet::Fleet.Compare.Candidates] = []
            var passed: Swift.Set<Fleet::Fleet.Repository.Slug> = []
            let answered = added.compactMap { file, declaration in
                answers[Fleet::Fleet.Compare.Answer.location(of: declaration.words)].map { (file, declaration, $0) }
            }
            for (file, declaration, answer) in answered {
                if answer.left > 0 {
                    result.said.append(
                        "\(subject): census cut \(answer.left) matches of \(declaration.words.joined(separator: " ")), "
                            + "so \(declaration.signature) may miss some"
                    )
                }
                var taken: [Fleet::Fleet.Compare.Candidate] = []
                let words = declaration.words
                for candidate in answer.candidates where candidate.isCallable && candidate.isShipped && candidate.names(words) {
                    guard let pin = pins[candidate.repository] else { continue }
                    if let held = stale[candidate.repository] {
                        if !held { taken.append(candidate) }
                        continue
                    }
                    let older = isOlder(candidate.head, than: pin, in: root, git: git)
                    stale[candidate.repository] = older
                    if older {
                        passed.insert(candidate.repository)
                    } else {
                        taken.append(candidate)
                    }
                }
                var found = Fleet::Fleet.Compare.Candidates(declaration: declaration, file: file, found: taken)
                let near = Swift.Set(taken.map(\.repository))
                for repository in near.sorted(by: { $0.description < $1.description }) {
                    let types: Swift.Set<Swift.String>
                    if let held = symbols[repository] {
                        types = held
                    } else {
                        types = await Self.types(of: repository, fetch: fetch)
                        symbols[repository] = types
                    }
                    if !types.isDisjoint(with: declaration.references.types) { found.using.insert(repository) }
                }
                if !found.ordered.isEmpty { candidates.append(found) }
            }
            if !passed.isEmpty {
                result.said.append(
                    "\(subject): census's interface is older than the commit taken of \(passed.map(\.description).sorted().joined(separator: ", ")), "
                        + "so \(passed.count == 1 ? "it gives" : "they give") no note"
                )
            }
            result.notes = notes(of: candidates, pins: pins, in: root)
            return result
        }

        private static func answers(
            at locations: [Swift.String],
            fetch: @escaping @Sendable (Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Swift.String: Fleet::Fleet.Compare.Answer] {
            let read: [Swift.Result<Fleet::Fleet.Compare.Answer, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 8).map(locations) { location in
                do throws(Fleet::Fleet.Error) {
                    return .success(try Fleet::Fleet.Compare.Answer(json: try await fetch(location)))
                } catch {
                    return .failure(error)
                }
            }
            var answers: [Swift.String: Fleet::Fleet.Compare.Answer] = [:]
            for (location, answer) in zip(locations, read) { answers[location] = try Fleet.Application.Compose.value(of: answer) }
            return answers
        }

        private static func types(
            of repository: Fleet::Fleet.Repository.Slug,
            fetch: @escaping @Sendable (Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String
        ) async -> Swift.Set<Swift.String> {
            do throws(Fleet::Fleet.Error) {
                return Fleet::Fleet.Compare.Answer.types(
                    of: try await fetch("https://rule.codes/packages/\(repository)/interface.json")
                )
            } catch {
                return []
            }
        }

        static func added(
            at root: File.Path,
            git: Git.Client
        ) throws(Fleet::Fleet.Error) -> [(file: Git.Path, declaration: Fleet::Fleet.Compare.Declaration)] {
            let comparison = try Fleet.Application.Lint.Comparison(at: root, git: git)
            let prefix = Fleet.Application.Lint.folder(
                of: "\(root)",
                in: try Fleet::Fleet.Error.naming("cannot read the Git checkout at \(root)", as: Fleet::Fleet.Error.unmeasured) { () throws(Git.Client.Error) in
                    try git.top(at: root)
                }
            )
            var held: Swift.Set<Swift.String> = []
            let sources = (comparison.files + comparison.deleted).filter { $0.hasPrefix("Sources/") }
            let based = try Fleet.Application.Lint.Comparison.contents(
                of: sources,
                at: comparison.base,
                prefix: prefix,
                in: root,
                git: git
            )
            for bytes in based.values {
                let source = Fleet::Fleet.Compare.Source(Swift.String(decoding: bytes, as: Swift.UTF8.self))
                held.formUnion(source.declarations.map(\.key))
            }
            var added: [(file: Git.Path, declaration: Fleet::Fleet.Compare.Declaration)] = []
            let written = comparison.files.filter { $0.hasPrefix("Sources/") && !$0.contains("/Generated/") }
            for path in written.compactMap(Git.Path.init(rawValue:)) {
                for declaration in [text(of: "\(path)", in: root)].compactMap(\.self).flatMap({ Fleet::Fleet.Compare.Source($0).declarations })
                where (declaration.length >= Fleet::Fleet.Compare.Declaration.lines || declaration.body.isWhole) && !held.contains(declaration.key) {
                    added.append((path, declaration))
                }
            }
            return added
        }

        static func isOlder(
            _ old: Git.Object.ID?,
            than pin: Fleet::Fleet.Compare.Pins.Pin,
            in root: File.Path,
            git: Git.Client
        ) -> Swift.Bool {
            guard let old, old != pin.revision else { return false }
            do {
                let checkout = root / File.Path(".build/checkouts/\(pin.checkout)")
                return try git.contains(commit: old, at: checkout) && git.ancestor(old, of: pin.revision, at: checkout)
            } catch {
                return false
            }
        }

        private static func notes(
            of candidates: [Fleet::Fleet.Compare.Candidates],
            pins: Fleet::Fleet.Compare.Pins,
            in root: File.Path
        ) -> [Swift.String] {
            let nearest = candidates.map { entry in entry.ordered.prefix(1).map(entry.rank) }
            let ranked = Swift.Set(nearest.joined()).sorted().flatMap { rank in
                zip(nearest, candidates).filter { $0.0 == [rank] }.map(\.1)
            }
            var notes: [Swift.String] = []
            for entry in ranked {
                for candidate in entry.ordered {
                    guard notes.count < Fleet::Fleet.Compare.Candidates.push else { return notes }
                    let place = pins[candidate.repository].flatMap { place(of: candidate, in: $0, under: root) }
                    notes.append(
                        "\(entry.file):\(entry.declaration.line):1: note: [compare with] "
                            + "\(entry.declaration.signature): compare with \(candidate.name) in \(candidate.repository) "
                            + "(\(place ?? "module \(candidate.module)")): `\(candidate.declaration)`. "
                            + "Would one call to it leave nothing of this body?"
                    )
                }
            }
            return notes
        }

        private static func place(
            of candidate: Fleet::Fleet.Compare.Candidate,
            in pin: Fleet::Fleet.Compare.Pins.Pin,
            under root: File.Path
        ) -> Swift.String? {
            let folder = "Sources/\(Swift.String(candidate.module.map { $0 == "_" ? " " : $0 }))"
            let base = candidate.path.suffix(1).joined()
            let owner = candidate.path.dropLast()
            do {
                let checkout = root / File.Path(".build/checkouts/\(pin.checkout)")
                var files: [Swift.String] = []
                try File.Directory(checkout / (try File.Path(folder))).walk.files { file in
                    files.append("\(file.path)")
                    return .continue
                }
                let prefix = "\(checkout)/"
                for path in files.sorted() where path.hasSuffix(".swift") && path.hasPrefix(prefix) {
                    let name = Swift.String(path.dropFirst(prefix.count))
                    guard let text = text(of: name, in: checkout), text.contains(base) else { continue }
                    let declaration = Fleet::Fleet.Compare.Source(text).declarations.first { declaration in
                        declaration.name == base && declaration.owner.last == owner.last
                            && (declaration.kind == .property || declaration.labels == candidate.labels)
                    }
                    if let declaration { return "\(pin.checkout)/\(name):\(declaration.line)" }
                }
            } catch {
                return nil
            }
            return nil
        }

        static func text(of file: Swift.String, in root: File.Path) -> Swift.String? {
            do {
                let bytes = try File(root / (try File.Path(file))).read.bytes()
                return Swift.String(decoding: bytes.map(\.bitPattern), as: Swift.UTF8.self)
            } catch {
                return nil
            }
        }
    }
#endif
