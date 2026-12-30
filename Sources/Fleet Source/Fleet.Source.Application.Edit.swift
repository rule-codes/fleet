#if Command
    import Byte
    import File_System
    package import Git
    import NIST_FIPS_180
    package import Fleet
    package import Fleet_Source_Policy
    internal import Fleet_Source_Profile
    import Fleet_Source_Workspace
    import Source_Execution
    import Source_Linter
    package import Source_Measurement
    internal import Source_Profile
    import Source_Repair
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Source.Application {
        package func unlist(
            _ paths: [Git.Path],
            root: Swift.String,
            git: Swift.String
        ) async throws(Fleet.Error) {
            guard !paths.isEmpty else { return }
            let result = await process.run(
                git,
                ["rm", "--cached", "--quiet", "--ignore-unmatch", "--"] + paths.map(\.description),
                root,
                [:]
            )
            guard result.status == 0 else {
                throw .process("git could not take the repaired paths out of its index: \(result.diagnostics)")
            }
        }

        package func mend(
            subject: Fleet::Fleet.Source.Subject,
            bundle: Fleet.Source.Bundle,
            paths: [Git.Path],
            only: Swift.Set<Git.Path>? = nil,
            rules wanted: Swift.Set<Swift.String> = [],
            preparation: Fleet.Source.Preparation,
            rounds: Swift.Int = 24
        ) async throws(Fleet.Error) -> Fleet.Source.Repaired {
            let unknown = wanted.subtracting(bundle.rules.map(\.token)).sorted()
            guard unknown.isEmpty else {
                throw .configuration("no rule of the \(bundle.token) bundle is named \(unknown.joined(separator: ", "))")
            }
            try Self.accept(preparation, for: subject)
            let linter = Fleet::Fleet.Source.Engine.ID("swift-linter")
            let profile = profile(of: bundle, for: subject, with: preparation)
            let execution = try Self.execution { () throws(Fleet::Fleet.Source.Execution.Error) in try .init(drivers: [self.linter]) }

            let files = Self.files(root: subject.root)
            let holder = File.Directory(
                try Fleet.Error.naming("cannot name a temporary directory") { () throws(File.Path.Temporary.Error) in
                    try File.Path.Temporary.unique(prefix: "rule-source-repair-")
                }
            )
            defer { Fleet.Source.Acquisition.discard(holder.path) }
            let named = subject.root.split(separator: "/").suffix(1).first { !$0.hasPrefix(".") } ?? "package"
            let scratch = holder[directory: try Fleet.Source.Acquisition.component(Swift.String(named))]
            let staged = Self.files(root: scratch.description)
            let prefix = Self.prefix(of: scratch.description)
            let artifacts = Self.path(of: preparation.directory.description, under: Self.prefix(of: subject.root))

            var originals: [Git.Path: [Swift.UInt8]] = [:]
            for path in paths where artifacts.map({ path.isWithin($0) }) != true {
                guard case .success(let contents) = files.read(path.description) else { continue }
                originals[path] = contents
                try Self.stage(contents, at: path, in: staged)
            }
            for path in subject.paths(of: .swift) where originals[path] == nil {
                throw .filesystem("cannot read \(path)")
            }

            func selected(_ path: Git.Path) -> Swift.Bool {
                if upstream?.kept.contains(path.description) == true || Self.isGenerated(path) { return false }
                guard let only else { return true }
                return only.contains(path) || originals[path] == nil
            }
            func chosen(_ rule: Fleet::Fleet.Source.Check.ID) -> Swift.Bool {
                wanted.isEmpty ? !Fleet.Source.Bundle.asked.contains(rule.token) : wanted.contains(rule.token)
            }

            var state = originals
            var pending: [Edit] = []
            var refused: Swift.Set<Swift.String> = []
            var declined: [Swift.String: Swift.String] = [:]
            var seen: Swift.Set<Swift.String> = []
            var remaining = rounds
            var governed: [Git.Path] = []
            var repairs: [Fleet.Source.Repaired.Repair] = []
            var narrow = try only.map { only throws(Fleet.Error) in
                try Self.execution { () throws(Fleet::Fleet.Source.Execution.Error) in try .init(drivers: [self.linter(only: only)]) }
            }
            while true {
                let copy = try Fleet.Source.Workspace.subject(
                    identity: subject.identity,
                    root: scratch,
                    paths: state.keys.sorted().map(\.description)
                )
                governed = copy.governed.paths(of: .swift)
                let measurement = try Self.only(await (narrow ?? execution).measure(copy, profile: profile, engines: [linter]), of: linter)
                var found: [Git.Path: [Fleet::Fleet.Source.Check.ID]] = [:]
                for verdict in passing([measurement], root: prefix).map(\.verdict) {
                    switch verdict {
                    case .clean, .notRequested: break

                    case .findings(let findings):
                        for finding in findings {
                            if let path = Self.path(of: finding, under: prefix) { found[path, default: []].append(finding.rule) }
                        }

                    case .unmeasured(let reasons):
                        throw .process("swift-linter did not measure the staged repair: \(Self.text(reasons))")
                    }
                }
                func rules(in paths: [Git.Path]) -> [Fleet::Fleet.Source.Check.ID] { paths.flatMap { found[$0] ?? [] } }
                let excused = Swift.Set(
                    measurement.suppressions.compactMap { finding in
                        Self.path(of: finding, under: prefix).map { Self.key(finding.rule, $0) }
                    }
                )
                let proposals = measurement.repairs.filter { chosen($0.rule) }
                    .compactMap { evidence -> Proposal? in
                        guard case .edits(let edits) = evidence.disposition, let file = Self.path(of: evidence.file, under: prefix),
                            selected(file), rules(in: [file]).contains(evidence.rule)
                        else { return nil }
                        return .init(rule: evidence.rule, file: file, edits: edits)
                    }
                    .sorted { ($0.file, $0.rule.token) < ($1.file, $1.rule.token) }

                if narrow != nil {
                    if proposals.isEmpty { break }
                    narrow = nil
                    continue
                }

                var reverted = false
                for edit in pending {
                    let now = rules(in: edit.changes.map(\.path))
                    let cleared = now.count { $0 == edit.rule } < edit.found.count { $0 == edit.rule }
                    let traded = Swift.Set(now).contains { rule in now.count { $0 == rule } > edit.found.count { $0 == rule } }
                    guard !cleared || traded else {
                        for change in edit.changes {
                            repairs.append(
                                .init(
                                    rule: edit.rule.token,
                                    file: change.path,
                                    lines: Fleet.Source.Repaired.Repair.lines(before: change.before, after: change.after)
                                )
                            )
                        }
                        continue
                    }
                    for change in edit.changes {
                        try Self.stage(change.before, at: change.path, in: staged)
                        state[change.path] = change.before
                    }
                    refused.insert(edit.identity)
                    declined[edit.file.description] =
                        cleared
                        ? "the repair of '\(edit.rule.token)' made a finding of another rule and was taken back"
                        : "the repair of '\(edit.rule.token)' cleared no finding and was taken back"
                    reverted = true
                }
                pending = []
                if reverted { continue }
                guard remaining > 0, seen.insert("\(refused.count) \(Self.digest(of: state))").inserted else { break }
                remaining -= 1

                var touched: Swift.Set<Git.Path> = []
                for proposal in proposals {
                    guard let contents = state[proposal.file] else { continue }
                    let key = Self.key(proposal.rule, proposal.file)
                    guard !excused.contains(key) else {
                        declined[proposal.file.description] = "a finding of '\(proposal.rule.token)' is suppressed there, so its repair is a person's"
                        continue
                    }
                    let identity = key + "\u{0}" + Self.digest(contents)
                    guard !refused.contains(identity) else { continue }
                    let changes: [Change]
                    switch Self.changes(of: proposal.edits, prefix: prefix, in: state) {
                    case .success(let proposed):
                        changes = proposed.sorted { $0.key < $1.key }.map { .init(path: $0.key, before: state[$0.key], after: $0.value) }
                        if let reason = refusal(of: changes, rule: proposal.rule.token) {
                            declined[proposal.file.description] = reason
                            continue
                        }

                    case .failure(let reason):
                        declined[proposal.file.description] = "the repair of '\(proposal.rule.token)' cannot be applied: \(reason)"
                        continue
                    }
                    let paths = changes.map(\.path)
                    guard touched.isDisjoint(with: paths) else { continue }
                    touched.formUnion(paths)
                    for change in changes {
                        try Self.stage(change.after, at: change.path, in: staged)
                        state[change.path] = change.after
                    }
                    pending.append(.init(rule: proposal.rule, file: proposal.file, identity: identity, found: rules(in: paths), changes: changes))
                }
                if pending.isEmpty { break }
            }

            governed = governed.filter(selected)
            if wanted.isEmpty, !governed.isEmpty {
                let engine = try Self.engine(.init("swiftlint"), of: profile)
                let correctable = Fleet.Source.Policy.current.lint.correctable.map(\.token)
                let names = governed.map { prefix + $0.description }
                let correcting = Self.rules(in: await lint(correctable, in: names, under: scratch, with: engine), prefix: prefix)
                for path in governed where correcting[path.description]?.contains("invisible_character") == true {
                    guard let contents = state[path], case let escaped = Fleet.Source.Literals.escaped(contents), escaped != contents,
                        !changes(contents, to: escaped)
                    else { continue }
                    try Self.stage(escaped, at: path, in: staged)
                    repairs.append(
                        .init(
                            rule: "invisible_character",
                            file: path,
                            lines: Fleet.Source.Repaired.Repair.lines(before: contents, after: escaped)
                        )
                    )
                    state[path] = escaped
                }
                let corrected = await correct(correctable, in: names, under: scratch, with: engine)
                if corrected.status == 0 {
                    for path in governed {
                        guard let before = state[path], case .success(var contents) = staged.read(path.description), before != contents
                        else { continue }
                        var tokens = correcting[path.description] ?? []
                        if let objection = objection(to: contents, in: before) {
                            let single = try await correct(tokens, from: before, at: path, staged: staged, prefix: prefix, under: scratch, with: engine)
                            declined[path.description] = objection(tokens.filter { !single.tokens.contains($0) }.joined(separator: ", "))
                            contents = single.contents
                            tokens = single.tokens
                            guard before != contents else { continue }
                        }
                        let rule = tokens.isEmpty ? "swiftlint" : tokens.joined(separator: ", ")
                        if !Self.parses(contents), Self.parses(before) {
                            try Self.stage(before, at: path, in: staged)
                            declined[path.description] = Self.unparsed(rule: rule, file: path)
                            continue
                        }
                        repairs.append(
                            .init(rule: rule, file: path, lines: Fleet.Source.Repaired.Repair.lines(before: before, after: contents))
                        )
                        state[path] = contents
                    }
                } else {
                    declined["swiftlint --fix"] =
                        "SwiftLint corrected nothing: status \(corrected.status): \(corrected.diagnostics)"
                }
                let linted = await lint(engine.rules.map(\.token), in: names, under: scratch, with: engine)
                for (name, disables) in Self.superfluousDisables(in: linted, prefix: prefix) {
                    guard let path = Git.Path(rawValue: name), selected(path), let contents = state[path] else { continue }
                    let text = Swift.String(decoding: contents, as: Swift.UTF8.self)
                    let mended = Swift.Array(Self.withoutSuperfluousDisables(text, disables).utf8)
                    guard mended != contents else { continue }
                    guard Self.parses(mended) || !Self.parses(contents) else {
                        declined[name] = Self.unparsed(rule: "superfluous_disable_command", file: path)
                        continue
                    }
                    repairs.append(
                        .init(
                            rule: "superfluous_disable_command",
                            file: path,
                            lines: Fleet.Source.Repaired.Repair.lines(before: contents, after: mended)
                        )
                    )
                    state[path] = mended
                }
            }

            let outcome = Outcome(from: originals, to: state)
            let refusals = declined.map { Fleet.Source.Repaired.Declined(file: $0.key, reason: $0.value) }
            guard !outcome.operations.isEmpty else { return .init(rewritten: [], declined: refusals) }
            let written = Swift.Set(outcome.rewritten + outcome.added + outcome.deleted + outcome.moved.flatMap { [$0.from, $0.to] })

            let sources = Fleet::Fleet.Source.Files.digest(
                subject.paths(of: .swift).compactMap { path in originals[path].map { .init(path: path, contents: $0) } }
            )
            let digest = try Self.digest(of: profile)
            try Self.apply(
                .init(
                    subject: try Self.binding(of: subject),
                    profile: digest,
                    sources: sources,
                    operations: outcome.operations,
                    refusals: [],
                    postconditions: outcome.postconditions
                ),
                to: subject,
                profile: digest,
                sources: sources,
                files: files
            )
            return .init(
                rewritten: outcome.rewritten.map(\.description),
                added: outcome.added.map(\.description),
                deleted: outcome.deleted.map(\.description),
                moved: outcome.moved.map { .init(from: $0.from.description, to: $0.to.description) },
                declined: refusals,
                repairs: repairs.filter { written.contains($0.file) }
            )
        }
    }

    extension Fleet.Source.Application {
        private func lint(
            _ rules: [Swift.String],
            in files: [Swift.String],
            under scratch: File.Directory,
            with engine: Fleet::Fleet.Source.Profile.Engine
        ) async -> Swift.String {
            await process.run(
                engine.executable,
                [
                    "lint", "--quiet", "--no-cache", "--silence-deprecation-warnings", "--reporter", "json",
                    "--config", engine.configuration.path.description,
                ]
                    + rules.flatMap { ["--only-rule", $0] }
                    + files,
                scratch.description,
                engine.environment
            ).output
        }

        private func correct(
            _ rules: [Swift.String],
            in files: [Swift.String],
            under scratch: File.Directory,
            with engine: Fleet::Fleet.Source.Profile.Engine
        ) async -> Fleet::Fleet.Source.Engine.Process.Result {
            await process.run(
                engine.executable,
                [
                    "lint", "--fix", "--quiet", "--no-cache", "--silence-deprecation-warnings",
                    "--config", engine.configuration.path.description,
                ]
                    + rules.flatMap { ["--only-rule", $0] }
                    + files,
                scratch.description,
                engine.environment
            )
        }

        private func correct(
            _ rules: [Swift.String],
            from original: [Swift.UInt8],
            at path: Git.Path,
            staged: Fleet::Fleet.Source.Repair.Disk,
            prefix: Swift.String,
            under scratch: File.Directory,
            with engine: Fleet::Fleet.Source.Profile.Engine
        ) async throws(Fleet.Error) -> (contents: [Swift.UInt8], tokens: [Swift.String]) {
            var kept = original
            var tokens: [Swift.String] = []
            try Self.stage(kept, at: path, in: staged)
            for rule in rules {
                let corrected = await correct([rule], in: [prefix + path.description], under: scratch, with: engine)
                guard corrected.status == 0, case .success(let contents) = staged.read(path.description),
                    objection(to: contents, in: original) == nil
                else {
                    try Self.stage(kept, at: path, in: staged)
                    continue
                }
                kept = contents
                tokens.append(rule)
            }
            return (kept, tokens)
        }

        private func objection(to after: [Swift.UInt8], in before: [Swift.UInt8]) -> ((Swift.String) -> Swift.String)? {
            if Fleet.Source.Literals.altered(before, to: after) { return Self.altering(rule:) }
            if Fleet.Source.Imports.lost(from: before, to: after) { return Self.unimporting(rule:) }
            guard changes(before, to: after) else { return nil }
            return Self.kept(rule:)
        }

        private func refusal(of changes: [Change], rule: Swift.String) -> Swift.String? {
            if let broken = changes.first(where: { change in
                change.after.map { !Self.parses($0) } == true && change.before.map(Self.parses) != false
            }) {
                return Self.unparsed(rule: rule, file: broken.path)
            }
            if let generated = changes.first(where: { Self.isGenerated($0.path) }) {
                return "the repair of '\(rule)' would change \(generated.path), which a generator writes, and was not applied"
            }
            guard let upstream else { return nil }
            if let gone = changes.first(where: { $0.after == nil && upstream.files.contains($0.path.description) }) {
                return "the repair of '\(rule)' would take \(gone.path) away, a file of the fork's upstream, and was not applied"
            }
            if let kept = changes.first(where: { upstream.kept.contains($0.path.description) }) {
                return "the repair of '\(rule)' would change \(kept.path), which the fork keeps as its upstream has it, and was not applied"
            }
            func text(_ bytes: [Swift.UInt8]) -> Swift.String { Swift.String(decoding: bytes, as: Swift.UTF8.self) }
            let lost = Fleet.Source.Surface.lost(
                from: changes.compactMap { $0.before.map(text) },
                to: changes.compactMap { $0.after.map(text) },
                in: upstream
            )
            return lost.isEmpty ? nil : Self.kept(rule: rule)
        }
    }

    extension Fleet.Source.Application {
        private struct Proposal {
            let rule: Fleet::Fleet.Source.Check.ID
            let file: Git.Path
            let edits: [Fleet::Fleet.Source.Repair.Evidence.Edit]
        }

        private struct Change {
            let path: Git.Path
            let before: [Swift.UInt8]?
            let after: [Swift.UInt8]?
        }

        private struct Edit {
            let rule: Fleet::Fleet.Source.Check.ID
            let file: Git.Path
            let identity: Swift.String
            let found: [Fleet::Fleet.Source.Check.ID]
            let changes: [Change]
        }

        private static func key(_ rule: Fleet::Fleet.Source.Check.ID, _ file: Git.Path) -> Swift.String {
            rule.token + "\u{0}" + file.description
        }

        static func digest(_ contents: [Swift.UInt8]) -> Swift.String {
            NIST.FIPS.`180`.SHA256.digest(contents.map(Byte.init(_:))).hex
        }

        private static func digest(of state: [Git.Path: [Swift.UInt8]]) -> Swift.String {
            let lines = state.sorted { $0.key < $1.key }.map { "\($0.key)\u{0}\(digest($0.value))\n" }
            return digest(Swift.Array(lines.joined().utf8))
        }

        static func altering(rule: Swift.String) -> Swift.String {
            "the repair of '\(rule)' would change what a string literal holds and was not applied"
        }

        static func unimporting(rule: Swift.String) -> Swift.String {
            "the repair of '\(rule)' would take away an import that no other import stands in for under the same conditions and was not applied"
        }

        static func isGenerated(_ path: Git.Path) -> Swift.Bool {
            path.description.split(separator: "/").dropLast().contains("Generated")
        }

        static func parses(_ contents: [Swift.UInt8]) -> Swift.Bool {
            !SwiftParser.Parser.parse(source: Swift.String(decoding: contents, as: Swift.UTF8.self)).hasError
        }

        static func unparsed(rule: Swift.String, file: Git.Path) -> Swift.String {
            "the repair of '\(rule)' left \(file) with Swift that does not parse and was taken back"
        }

        static func stage(
            _ contents: [Swift.UInt8]?,
            at path: Git.Path,
            in staged: Fleet::Fleet.Source.Repair.Disk
        ) throws(Fleet.Error) {
            try Fleet.Error.naming("cannot stage \(path)") { () throws(Fleet::Fleet.Source.Reason) in
                if let contents {
                    try staged.write(path.description, contents).get()
                } else if staged.exists(path.description) {
                    try staged.delete(path.description).get()
                }
            }
        }

        static func changes(
            of edits: [Fleet::Fleet.Source.Repair.Evidence.Edit],
            prefix: Swift.String,
            in state: [Git.Path: [Swift.UInt8]]
        ) -> Result<[Git.Path: [Swift.UInt8]?], Fleet.Source.Repaired.Refusal> {
            var changes: [Git.Path: [Swift.UInt8]?] = [:]
            func current(_ path: Git.Path) -> [Swift.UInt8]? {
                if let change = changes[path] { return change }
                return state[path]
            }
            func source(_ text: Swift.String) -> Git.Path? {
                text.hasSuffix(".swift") ? Git.Path(rawValue: relative(text, to: prefix)) : nil
            }
            func free(_ path: Git.Path) -> Swift.Bool {
                guard current(path) == nil else { return false }
                let folded = path.description.lowercased().split(separator: "/")
                func clashes(_ other: Git.Path) -> Swift.Bool {
                    let components = other.description.lowercased().split(separator: "/")
                    guard components != folded else { return true }
                    return folded.count > 2 && components.count > 2 && components.last == folded.last
                        && components.prefix(2).elementsEqual(folded.prefix(2))
                }
                return !state.keys.contains { current($0) != nil && clashes($0) }
                    && !changes.contains { $0.value != nil && clashes($0.key) }
            }
            for edit in edits {
                switch edit {
                case .rewrite(let path, let contents):
                    guard let path = source(path) else { return .failure(.init("\(path) is no source file of the package")) }
                    guard current(path) != nil else { return .failure(.init("\(path) is not there to rewrite")) }
                    changes[path] = .some(Swift.Array(contents.utf8))

                case .create(let path, let contents):
                    guard let path = source(path) else { return .failure(.init("\(path) is no source file of the package")) }
                    guard free(path) else { return .failure(.init("\(path) is there already")) }
                    changes[path] = .some(Swift.Array(contents.utf8))

                case .move(let from, let to):
                    guard let from = source(from), let to = source(to) else {
                        return .failure(.init("\(from) or \(to) is no source file of the package"))
                    }
                    guard let contents = current(from) else { return .failure(.init("\(from) is not there to move")) }
                    changes[from] = .some(nil)
                    guard free(to) else { return .failure(.init("\(to) is there already")) }
                    changes[to] = .some(contents)

                case .delete(let path):
                    guard let path = source(path) else { return .failure(.init("\(path) is no source file of the package")) }
                    guard current(path) != nil else { return .failure(.init("\(path) is not there to remove")) }
                    changes[path] = .some(nil)
                }
            }
            return .success(changes)
        }
    }
#endif
