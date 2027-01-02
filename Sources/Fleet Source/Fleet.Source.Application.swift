#if Command
    import Async_Fanout
    import Byte
    package import File_System
    package import Git
    import JSON
    import NIST_FIPS_180
    import Process
    package import Fleet
    package import Fleet_Source_Policy
    import Fleet_Source_Profile
    import Fleet_Source_Workspace
    import Lint_Check_Execution
    import Lint_Check_Runner
    package import Lint_Check
    import Lint_Check_Repair
    package import Lint_Check_Report
    import Lint_Check_Swift_Format

    extension Fleet.Source {
        package struct Application: Sendable {
            package let process: Lint.Check.Engine.Process
            package let standing: Fleet::Fleet.Repository.Standing?

            package let linter: Lint.Check.Engine.Driver

            let narrows: Swift.Bool

            init(
                process: Lint.Check.Engine.Process,
                standing: Fleet::Fleet.Repository.Standing? = nil,
                linter: Lint.Check.Engine.Driver? = nil
            ) {
                self.process = process
                self.standing = standing
                self.linter = linter ?? Self.baked
                self.narrows = linter == nil
            }

            package init(timeout: Swift.Duration = .seconds(300), standing: Fleet::Fleet.Repository.Standing? = nil) {
                self.standing = standing
                self.linter = Self.baked
                self.narrows = true
                self.process = .init { executable, arguments, directory, environment in
                    func refused(_ error: any Swift.Error) -> Lint.Check.Engine.Process.Result {
                        .init(status: 127, output: "", diagnostics: "cannot execute \(executable): \(error)")
                    }
                    let folder: File.Path
                    do throws(File.Path.Error) { folder = try File.Path(directory) } catch { return refused(error) }
                    do throws(Process.Error) {
                        let output = try Process.Spawn.run(
                            .init(
                                executable: executable,
                                arguments: arguments,
                                environment: environment.isEmpty ? nil : environment,
                                stdin: .inherit,
                                stdout: .pipe,
                                stderr: .pipe,
                                directory: folder,
                                timeout: timeout
                            )
                        )
                        return .init(
                            status: Self.status(output.status),
                            output: Self.text(captured: output.stdout),
                            diagnostics: Self.text(captured: output.stderr)
                        )
                    } catch {
                        return refused(error)
                    }
                }
            }
        }
    }

    extension Fleet.Source.Application {
        static func status(_ status: Process.Status) -> Swift.Int32 {
            switch status {
            case .exited(let code): code
            case .signaled(let signal), .stopped(let signal): 128 &+ signal
            }
        }

        static func text(captured bytes: [Swift.UInt8]?) -> Swift.String {
            Swift.String(decoding: bytes ?? [], as: Swift.UTF8.self)
        }

        static func prefix(of root: Swift.String) -> Swift.String {
            root.hasSuffix("/") ? root : root + "/"
        }

        static func relative(_ text: Swift.String, to prefix: Swift.String) -> Swift.String {
            text.hasPrefix(prefix) ? Swift.String(text.dropFirst(prefix.count)) : text
        }

        static func path(of text: Swift.String, under prefix: Swift.String) -> Git.Path? {
            text.hasPrefix(prefix) ? Git.Path(rawValue: relative(text, to: prefix)) : nil
        }

        static func file(of finding: Lint.Check.Finding) -> Swift.String {
            finding.diagnostic.location.file.path?.string ?? finding.diagnostic.location.file.id
        }

        static func path(of finding: Lint.Check.Finding, under prefix: Swift.String) -> Git.Path? {
            finding.diagnostic.location.file.path.flatMap { path(of: $0.string, under: prefix) }
        }

        static func accept(_ preparation: Fleet.Source.Preparation, for subject: Lint.Check.Subject) throws(Fleet.Error) {
            guard preparation.binding == .package(try binding(of: subject)) else {
                throw .configuration("source preparation is for another subject than \(subject.identity)")
            }
            if let reason = staleness(of: preparation) {
                throw .configuration("source preparation is stale: \(reason)")
            }
        }

        func profile(
            of bundle: Fleet.Source.Bundle,
            for subject: Lint.Check.Subject,
            with preparation: Fleet.Source.Preparation,
            repair: Swift.Bool = false
        ) -> Lint.Check.Profile {
            let policy = Fleet.Source.Policy.current
            let format = repair ? policy.format.repair : policy.format.document
            return policy.profile(
                format: (
                    executable: preparation.format.executable, tool: preparation.format.tool,
                    configuration: preparation.location(of: format.path.description)
                ),
                lint: (
                    executable: preparation.lint.executable, tool: preparation.lint.tool.digest,
                    configuration: preparation.location(of: policy.lint.document.path.description)
                ),
                linter: (
                    executable: preparation.linter.executable, tool: preparation.linter.tool.digest,
                    configuration: preparation.location(of: "\(bundle.token)-source-linter-profile.json")
                ),
                bundle: bundle,
                linterRules: bundle.rules,
                repository: subject.repository.flatMap { Fleet.Repository.Coordinate($0, in: Fleet.organization) },
                repair: repair,
                linterEnvironment: linterEnvironment(swiftFormat: preparation.format.executable)
            )
        }

        static func engine(
            _ id: Lint.Check.Engine.ID,
            of profile: Lint.Check.Profile
        ) throws(Fleet.Error) -> Lint.Check.Profile.Engine {
            guard let engine = profile.engines.first(where: { $0.id == id }) else {
                throw .configuration("the source profile has no \(id.token) engine")
            }
            return engine
        }

        static func execution(
            _ register: () throws(Lint.Check.Execution.Error) -> Lint.Check.Execution
        ) throws(Fleet.Error) -> Lint.Check.Execution {
            try Fleet.Error.naming("cannot register source engines", as: Fleet.Error.configuration, trying: register)
        }
    }

    extension Fleet.Source.Application {
        package func repair(
            subject: Lint.Check.Subject,
            bundle: Fleet.Source.Bundle,
            only: Swift.Set<Git.Path>? = nil,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Fleet.Source.Repaired {
            try Self.accept(preparation, for: subject)
            let format = Lint.Check.Engine.ID("swift-format")
            let profile = profile(of: bundle, for: subject, with: preparation, repair: true)
            let engine = try Self.engine(format, of: profile)
            let driver = Lint.Check.Engine.Driver.format(process: process)
            let execution = try Self.execution { () throws(Lint.Check.Execution.Error) in try .init(drivers: [driver]) }

            let measured = try Self.only(await execution.measure(subject, profile: profile, engines: [format]), of: format)
            let findings: [Lint.Check.Finding]
            switch measured.verdict {
            case .clean, .notRequested: return .init(rewritten: [], declined: [])
            case .unmeasured(let reasons): throw .process("swift-format did not measure: \(Self.text(reasons))")
            case .findings(let found): findings = found
            }

            let prefix = Self.prefix(of: subject.root)
            let files = Self.files(root: subject.root)
            var originals: [Git.Path: [Byte]] = [:]
            for path in subject.paths(of: .swift) {
                originals[path] = try Fleet.Error.naming("cannot read \(path)") { () throws(Lint.Check.Reason) in
                    try files.read(path.description).get()
                }
            }
            let proposal = await driver.repair(subject.governed, engine)
            var proposed: [Git.Path: [Byte]] = [:]
            var declined: [Git.Path: Swift.String] = [:]
            for refusal in proposal.refusals {
                guard let path = Self.path(of: refusal.detail, under: prefix), only?.contains(path) ?? true else { continue }
                declined[path] = "swift-format could not rewrite it: \(refusal.code)"
            }
            for edit in proposal.edits {
                guard let path = Self.path(of: edit.path, under: prefix), only?.contains(path) ?? true,
                    let original = originals[path], original != edit.replacement,
                    upstream?.kept.contains(path.description) != true, !Self.isGenerated(path)
                else { continue }
                if !Self.parses(edit.replacement), Self.parses(original) {
                    declined[path] = Self.unparsed(rule: "swift-format", file: path)
                } else if Fleet.Source.Literals.altered(original, to: edit.replacement) {
                    declined[path] = Self.altering(rule: "swift-format")
                } else if changes(original, to: edit.replacement) {
                    declined[path] = Self.kept(rule: "swift-format")
                } else {
                    proposed[path] = edit.replacement
                }
            }

            let scratch = preparation.directory[directory: File.Path.Component(unchecked: "repair")]
            defer { Fleet.Source.Acquisition.discard(scratch.path) }
            var remeasured: Lint.Check.Measurement?
            while !proposed.isEmpty {
                let staged = try await Self.measure(
                    originals.merging(proposed) { _, replacement in replacement },
                    in: scratch,
                    as: subject,
                    profile: profile,
                    execution: execution
                )
                let leftover = Self.unrepaired(in: staged, prefix: prefix).intersection(proposed.keys)
                remeasured = staged
                if leftover.isEmpty { break }
                for path in leftover {
                    proposed[path] = nil
                    declined[path] = "its rewrite still has findings under the repair configuration"
                }
            }
            let refusals = declined.map { Fleet.Source.Repaired.Declined(file: $0.key.description, reason: $0.value) }
            guard let remeasured, !proposed.isEmpty else { return .init(rewritten: [], declined: refusals) }

            let rule = Lint.Check.Rule.ID(engine: format, token: "format")
            let planned = Lint.Check.Measurement(
                engine: measured.engine,
                subject: measured.subject,
                rules: .init(active: measured.rules.active, applicable: measured.rules.applicable),
                files: measured.files,
                observations: measured.observations,
                suppressions: measured.suppressions,
                repairs: proposed.map { path, replacement in
                    .init(
                        file: prefix + path.description,
                        rule: rule,
                        disposition: .edits([
                            .rewrite(
                                path: prefix + path.description,
                                contents: Swift.String(decoding: replacement, as: Swift.UTF8.self)
                            )
                        ])
                    )
                },
                controls: measured.controls,
                verdict: .findings(
                    findings.map { finding in
                        guard let path = Self.path(of: finding, under: prefix), proposed[path] != nil else { return finding }
                        return .init(rule: finding.rule, diagnostic: finding.diagnostic, repair: .automatic)
                    }
                )
            )
            let sources = Lint.Check.Files.digest(
                originals.map { path, contents in .init(path: path, contents: contents) }
            )
            let digest = try Self.digest(of: profile)
            let plan = try Fleet.Error.naming("source repair could not be staged", as: Fleet.Error.process) { () throws(Lint.Check.Reason) in
                try Lint.Check.Repair.Staging(
                    subject: subject,
                    profile: digest,
                    sources: sources,
                    measurements: [planned],
                    fileSystem: files
                ).finish(remeasured: [remeasured])
            }
            try Self.apply(plan, to: subject, profile: digest, sources: sources, files: files)
            return .init(
                rewritten: proposed.keys.map(\.description),
                declined: refusals,
                repairs: proposed.sorted { $0.key < $1.key }.map { path, replacement in
                    .init(
                        rule: "swift-format",
                        file: path,
                        lines: Fleet.Source.Repaired.Repair.lines(before: originals[path], after: replacement)
                    )
                }
            )
        }

        static func apply(
            _ plan: Lint.Check.Repair.Plan,
            to subject: Lint.Check.Subject,
            profile: Lint.Check.Profile.Digest,
            sources: Lint.Check.Files.Digest,
            files: Lint.Check.Repair.Disk
        ) throws(Fleet.Error) {
            let applied = Lint.Check.Repair.Transaction().apply([
                .init(plan: plan, subject: try binding(of: subject), profile: profile, sources: sources, files: files)
            ])
            try Fleet.Error.naming("source repair was not applied") { () throws(Lint.Check.Reason) in try applied.get() }
        }
    }

    extension Fleet.Source.Application {
        static func binding(
            of subject: Lint.Check.Subject
        ) throws(Fleet.Error) -> Lint.Check.Subject.Binding {
            do throws(JSON.Error) { return try subject.binding } catch {
                throw .configuration("source subject \(subject.identity) is not written as JSON: \(error)")
            }
        }

        static func digest(
            of profile: Lint.Check.Profile
        ) throws(Fleet.Error) -> Lint.Check.Profile.Digest {
            do throws(JSON.Error) { return try profile.digest } catch {
                throw .configuration("the source profile is not written as JSON: \(error)")
            }
        }

        private static func measure(
            _ contents: [Git.Path: [Byte]],
            in scratch: File.Directory,
            as subject: Lint.Check.Subject,
            profile: Lint.Check.Profile,
            execution: Lint.Check.Execution
        ) async throws(Fleet.Error) -> Lint.Check.Measurement {
            let files = files(root: scratch.description)
            for (path, bytes) in contents { try stage(bytes, at: path, in: files) }
            let copy = Lint.Check.Subject(
                identity: subject.identity,
                root: scratch.description,
                artifacts: subject.artifacts.compactMap { artifact in
                    contents[artifact.path].map { bytes in
                        .init(
                            path: artifact.path,
                            kind: artifact.kind,
                            purpose: artifact.purpose,
                            provenance: artifact.provenance,
                            digest: .init(NIST.FIPS.`180`.SHA256.digest(bytes.map(Byte.init(_:))).hex)
                        )
                    }
                }
            )
            let format = Lint.Check.Engine.ID("swift-format")
            let measured = try only(await execution.measure(copy, profile: profile, engines: [format]), of: format)
            if case .unmeasured(let reasons) = measured.verdict {
                throw .process("swift-format did not measure the staged repair: \(text(reasons))")
            }
            return relocated(measured, from: scratch.description, to: subject)
        }

        static func relocated(
            _ measurement: Lint.Check.Measurement,
            from scratch: Swift.String,
            to subject: Lint.Check.Subject
        ) -> Lint.Check.Measurement {
            let from = prefix(of: scratch)
            let to = prefix(of: subject.root)
            func moved(_ text: Swift.String) -> Swift.String {
                text.hasPrefix(from) ? to + relative(text, to: from) : text
            }
            func moved(_ path: File.Path) -> File.Path? { File.Path(checking: moved(path.string)) }
            func moved(_ finding: Lint.Check.Finding) -> Lint.Check.Finding {
                let location = finding.diagnostic.location
                let repair: Lint.Check.Repair.Capability =
                    if case .unavailable(let reason) = finding.repair {
                        .unavailable(.init(code: reason.code, detail: moved(reason.detail)))
                    } else {
                        finding.repair
                    }
                return .init(
                    rule: finding.rule,
                    diagnostic: .init(
                        location: .init(
                            fileID: moved(location.file.id),
                            filePath: location.file.path.flatMap(moved),
                            line: location.line,
                            column: location.column
                        ),
                        severity: finding.diagnostic.severity,
                        identifier: finding.diagnostic.identifier,
                        message: finding.diagnostic.message
                    ),
                    repair: repair
                )
            }
            let verdict: Lint.Check.Measurement.Verdict =
                if case .findings(let findings) = measurement.verdict {
                    .findings(findings.map(moved))
                } else {
                    measurement.verdict
                }
            return .init(
                engine: measurement.engine,
                subject: subject,
                rules: .init(active: measurement.rules.active, applicable: measurement.rules.applicable),
                files: measurement.files.map(moved),
                observations: measurement.observations.map {
                    .init(file: moved($0.file), rule: $0.rule, applicable: $0.applicable, coverage: $0.coverage)
                },
                suppressions: measurement.suppressions.map(moved),
                repairs: measurement.repairs.map { evidence in
                    let disposition: Lint.Check.Repair.Evidence.Disposition =
                        if case .refused(let reason) = evidence.disposition {
                            .refused(.init(code: reason.code, detail: moved(reason.detail)))
                        } else {
                            evidence.disposition
                        }
                    return .init(file: moved(evidence.file), rule: evidence.rule, disposition: disposition)
                },
                controls: measurement.controls,
                verdict: verdict
            )
        }

        private static func unrepaired(
            in measurement: Lint.Check.Measurement,
            prefix: Swift.String
        ) -> Swift.Set<Git.Path> {
            guard case .findings(let findings) = measurement.verdict else { return [] }
            return Swift.Set(findings.compactMap { path(of: $0, under: prefix) })
        }

        static func only(
            _ measurements: [Lint.Check.Measurement],
            of engine: Lint.Check.Engine.ID
        ) throws(Fleet.Error) -> Lint.Check.Measurement {
            guard measurements.count == 1, let measurement = measurements.first else {
                throw .process("\(engine.token) returned \(measurements.count) measurements, expected one")
            }
            return measurement
        }

        static func text(_ reasons: [Lint.Check.Reason]) -> Swift.String {
            reasons.map(\.description).joined(separator: "; ")
        }

        static func files(root: Swift.String) -> Lint.Check.Repair.Disk {
            @Sendable func file(_ text: Swift.String) -> Result<File, Lint.Check.Reason> {
                guard !text.isEmpty, !text.hasPrefix("/"), !text.split(separator: "/").contains("..") else {
                    return .failure(.init(code: "path-escape", detail: text))
                }
                guard let folder = File.Path(checking: root), let path = File.Path(checking: text) else {
                    return .failure(.init(code: "invalid-path", detail: text))
                }
                return .success(File(folder / path))
            }
            @Sendable func attempt<Value, Failure: Swift.Error>(
                _ code: Swift.String,
                _ text: Swift.String,
                _ body: () throws(Failure) -> Value
            ) -> Result<Value, Lint.Check.Reason> {
                do throws(Failure) { return .success(try body()) } catch {
                    return .failure(.init(code: code, detail: "\(text): \(error)"))
                }
            }
            @Sendable func made(_ code: Swift.String, _ text: Swift.String, for file: File) -> Result<Void, Lint.Check.Reason> {
                attempt(code, text) { () throws(File.System.Create.Directory.Error) in
                    if let parent = file.path.parent { try File.Directory(parent).create.recursive() }
                }
            }
            return .init(
                exists: { path in
                    if case .success(let file) = file(path) { return file.stat.exists }
                    return false
                },
                read: { path in
                    file(path).flatMap { file in
                        attempt("read", path) { () throws(Either<File.System.Read.Full.Error, Never>) in
                            try File.System.Read.Full.read(from: file.path) { span in
                                var result: [Byte] = []
                                result.reserveCapacity(span.count)
                                for index in span.indices { result.append(span[index]) }
                                return result
                            }
                        }
                    }
                },
                write: { path, contents in
                    file(path).flatMap { file in
                        made("write", path, for: file).flatMap {
                            attempt("write", path) { () throws(File.System.Write.Atomic.Error) in
                                try file.write.atomic(contentsOf: contents)
                            }
                        }
                    }
                },
                move: { from, to in
                    file(from).flatMap { source in
                        file(to).flatMap { destination in
                            made("move", to, for: destination).flatMap {
                                attempt("move", from) { () throws(File.System.Move.Error) in
                                    try File.System.Move.move(from: source.path, to: destination.path)
                                }
                            }
                        }
                    }
                },
                delete: { path in
                    file(path).flatMap { file in
                        attempt("delete", path) { () throws(File.System.Delete.Error) in try File.System.Delete.delete(at: file.path) }
                    }
                }
            )
        }
    }

    extension Fleet.Source.Application {
        package static func tools(cache: Swift.String?, home: Swift.String?) -> File.Directory? {
            let kept = File.Path("rule/source-tools")
            if let cache = absolute(cache) { return File.Directory(cache / kept) }
            if let home = absolute(home) { return File.Directory(home / File.Path(".cache") / kept) }
            return nil
        }

        private static func absolute(_ text: Swift.String?) -> File.Path? {
            guard let text, let path = File.Path(checking: text), path.isAbsolute else { return nil }
            return path
        }
    }

    extension Fleet.Source.Application {
        package func rules(
            subject: Lint.Check.Subject,
            bundle: Fleet.Source.Bundle,
            kinds: [Fleet.Source.Kind] = [],
            brief: Swift.Bool = false,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Swift.String {
            try Self.accept(preparation, for: subject)
            var environment = linterEnvironment(swiftFormat: preparation.format.executable)
            if let repository = subject.repository.flatMap({ Fleet.Repository.Coordinate($0, in: Fleet.organization) }) {
                environment[Fleet.Repository.Coordinate.variable] = repository.slug(in: Fleet.organization).description
            }
            let result = await process.run(
                preparation.linter.executable,
                ["--catalog", bundle.token] + kinds.map { "\($0)" } + (brief ? ["brief"] : []),
                subject.root,
                environment
            )
            guard result.status == 0, !result.output.isEmpty else {
                let said = (result.diagnostics.isEmpty ? result.output : result.diagnostics)
                    .split(whereSeparator: \.isNewline)
                    .joined(separator: " ")
                throw .process(
                    "the pinned swift-linter did not list its rules (exit \(result.status)): \(said); "
                        + "the list needs a runner published with --catalog and pinned in the source policy"
                )
            }
            return result.output
        }
    }

    extension Fleet.Source.Application {
        static let configurationSubject = "control:source-profile"

        static func configuration(
            policy: Fleet.Source.Policy,
            preparation: Fleet.Source.Preparation
        ) throws(Fleet.Error) -> (
            subject: Lint.Check.Subject,
            evidence: [Lint.Check.Artifact.Evidence]
        ) {
            let directory = preparation.directory
            let declared: [(artifact: Fleet.Source.Policy.Document, path: Git.Path)] =
                [
                    (policy.format.document, policy.format.document.path),
                    (policy.lint.document, policy.lint.document.path),
                ]
                + policy.bundles.map { bundle in
                    let artifact = policy.linter(
                        bundle: bundle,
                        rules: bundle.rules
                    )
                    return (
                        artifact,
                        "\(bundle.token)-\(artifact.path)"
                    )
                }
            var artifacts: [Lint.Check.Artifact] = []
            var evidence: [Lint.Check.Artifact.Evidence] = []
            for entry in declared {
                let declaration = entry.artifact
                let path = entry.path
                let file = directory[file: try Fleet.Source.Acquisition.component(path.description)]
                let actual: Lint.Check.Profile.Digest
                let readReason: Lint.Check.Reason?
                do throws(Fleet.Error) {
                    actual = try Self.digest(file: file.path)
                    readReason = nil
                } catch {
                    actual = .init("unreadable")
                    readReason = .init(code: "configuration-read", detail: "\(error)")
                }
                let artifact = Lint.Check.Artifact(
                    path: path,
                    kind: .configuration,
                    purpose: .generatedPolicy,
                    provenance: .generated(
                        .init(
                            owner: .init(Self.configurationSubject),
                            input: "Fleet.Source.Policy",
                            revision: policy.revision,
                            digest: .init(declaration.digest.hex)
                        )
                    ),
                    digest: .init(actual.hex)
                )
                let schema = Self.schema(file: file, expected: declaration.schema)
                let expected = Lint.Check.Artifact.Identity(
                    digest: .init(declaration.digest.hex),
                    schema: .init(declaration.schema)
                )
                let measured = Lint.Check.Artifact.Identity(
                    digest: .init(actual.hex),
                    schema: .init(schema.token)
                )
                let verdict: Lint.Check.Artifact.Verdict =
                    if let reason = readReason ?? schema.reason {
                        .unmeasured([reason])
                    } else if measured == expected {
                        .clean
                    } else {
                        .findings([
                            .init(code: "configuration-identity", detail: path.description)
                        ])
                    }
                artifacts.append(artifact)
                evidence.append(
                    .init(
                        subject: Self.configurationSubject,
                        artifact: artifact,
                        predicate: policy.configuration.predicate,
                        actual: measured,
                        expected: expected,
                        verdict: verdict
                    )
                )
            }
            return (
                subject: .init(
                    identity: Self.configurationSubject,
                    root: preparation.directory.path.string,
                    artifacts: artifacts
                ),
                evidence: evidence
            )
        }

        private static func schema(
            file: File,
            expected: Swift.String
        ) -> (token: Swift.String, reason: Lint.Check.Reason?) {
            let contents: Swift.String
            do throws(Either<File.System.Read.Full.Error, Never>) {
                contents = try file.read.full { bytes in
                    var storage: [Byte] = []
                    storage.reserveCapacity(bytes.count)
                    for index in bytes.indices { storage.append(bytes[index]) }
                    return Swift.String(decoding: storage, as: Swift.UTF8.self)
                }
            } catch {
                return ("unreadable", .init(code: "configuration-read", detail: file.description))
            }
            if expected.hasPrefix("swiftlint:") { return (expected, nil) }
            let (prefix, key) = expected.hasPrefix("swift-format:") ? ("swift-format:", "version") : ("swift-linter-profile:", "schema")
            do throws(JSON.Error) {
                guard let value = try JSON.parse(contents).dictionary?[key] else {
                    return ("malformed", .init(code: "configuration-schema", detail: "\(file) has no \(key)"))
                }
                return (prefix + "\(try Swift.Int(json: value))", nil)
            } catch {
                return ("malformed", .init(code: "configuration-schema", detail: "\(error)"))
            }
        }
    }

    extension Fleet.Source.Application {
        static var baked: Lint.Check.Engine.Driver {
            .linter(bundles: Fleet.Source.Bundle.bundles, generated: { Self.generated(in: $0) })
        }

        func linter(only: Swift.Set<Git.Path>?) -> Lint.Check.Engine.Driver {
            guard narrows, let only else { return linter }
            return .linter(
                bundles: Fleet.Source.Bundle.bundles,
                generated: { Self.generated(in: $0).union(Self.unlinted(in: $0, only: only)) }
            )
        }

        package static func unlinted(in subject: Lint.Check.Subject, only: Swift.Set<Git.Path>) -> Swift.Set<Git.Path> {
            Swift.Set(
                subject.governed.paths(of: .swift).filter { path in
                    !only.contains(path) && !path.components.suffix(1).contains { $0.hasPrefix("Package") && $0.hasSuffix(".swift") }
                }
            )
        }
    }

    extension Fleet.Source.Application {
        package static func generated(in subject: Lint.Check.Subject) -> Swift.Set<Git.Path> {
            let files = files(root: subject.root)
            return Swift.Set(
                subject.paths(of: .swift).filter { path in
                    guard case .success(let bytes) = files.read(path.description) else { return false }
                    return Lint.Check.Subject.isGenerated(bytes)
                }
            )
        }
    }

    extension Fleet.Source.Application {
        package static func bundle(
            _ token: Swift.String
        ) throws(Fleet.Error)
            -> Fleet.Source.Bundle
        {
            guard let bundle = Fleet.Source.Bundle(rawValue: token) else {
                throw .configuration("invalid source bundle \(token)")
            }
            return bundle
        }

        package func measure(
            subject: Lint.Check.Subject,
            bundle: Fleet.Source.Bundle,
            engines: Set<Lint.Check.Engine.ID>? = nil,
            jobs: Swift.Int? = nil,
            only: Swift.Set<Git.Path>? = nil,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Lint.Check.Report {
            let scope: Lint.Check.Report.Scope = engines == nil ? .workspace : .partial
            guard preparation.binding == .package(try Self.binding(of: subject)) else {
                return Self.unmeasuredReport(
                    scope: scope,
                    reason: .init(code: "stale-subject", detail: subject.identity)
                )
            }
            if let reason = Self.staleness(of: preparation) {
                return Self.unmeasuredReport(scope: scope, reason: reason)
            }
            let policy = Fleet.Source.Policy.current
            let execution = try Self.execution { () throws(Lint.Check.Execution.Error) in
                try .init(process: process, linter: linter(only: only))
            }
            let configuration = try Self.configuration(policy: policy, preparation: preparation)
            let requirements = Self.requirements(of: subject, bundle: bundle, engines: engines, only: only)
            let measurements = await Async.Fanout(jobs: Cardinal(Swift.UInt(clamping: jobs ?? 1))).map([subject]) { subject in
                await measured(subject, bundle: bundle, engines: engines, by: execution, with: preparation)
            }.flatMap(\.self)
            var identities: Swift.Set<Swift.String> = []
            let controls = measurements.flatMap(\.controls).filter { identities.insert($0.identity).inserted }
            let controlsByRule = Swift.Dictionary(grouping: controls, by: \.rule)
            let digests = preparation.profiles.sorted { $0.key < $1.key }.map(\.value.hex).joined(separator: ":")
            return .init(
                scope: scope,
                profile: .init(NIST.FIPS.`180`.SHA256.digest([Byte](utf8: digests)).hex),
                commitment: .init(
                    subjects: [subject, configuration.subject],
                    engines: policy.requiredEngines.map {
                        .init(
                            id: $0,
                            artifactKinds: [.swift],
                            controlPolicy: $0.token == "swift-linter" ? .required : .transitionalExternal
                        )
                    } + [
                        .init(id: policy.configuration.engine, artifactKinds: [.configuration])
                    ],
                    rules: Swift.Set(
                        requirements.flatMap(\.rules) + [policy.configuration.predicate]
                    ).map { rule in
                        .init(
                            id: rule,
                            controls: (controlsByRule[rule] ?? []).map(\.identity)
                        )
                    },
                    requirements: requirements,
                    predicates: [
                        .init(
                            id: policy.configuration.predicate,
                            artifactKinds: [.configuration]
                        )
                    ],
                    predicateRequirements: [
                        .init(
                            subject: configuration.subject.identity,
                            artifacts: configuration.subject.artifacts.map { $0.path },
                            predicates: [policy.configuration.predicate]
                        )
                    ]
                ),
                subjects: [subject, configuration.subject],
                references: [],
                measurements: measurements,
                artifacts: configuration.evidence,
                controls: controls
            )
        }

        private static func requirements(
            of subject: Lint.Check.Subject,
            bundle: Fleet.Source.Bundle,
            engines: Set<Lint.Check.Engine.ID>?,
            only: Swift.Set<Git.Path>?
        ) -> [Lint.Check.Report.Commitment.Requirement] {
            let format = Lint.Check.Engine.ID("swift-format")
            let artifacts = subject.governed.paths(of: .swift)
            let skipped = only.map { unlinted(in: subject, only: $0) } ?? []
            let linted = subject.governed.linted(generated: generated(in: subject).union(skipped))
            let required: [(engine: Lint.Check.Engine.ID, artifacts: [Git.Path], rules: [Lint.Check.Rule.ID])] = [
                (format, artifacts, [.init(engine: format, token: "format")]),
                (.init("swiftlint"), artifacts, Fleet.Source.Policy.current.lint.rules),
                (.init("swift-linter"), linted, bundle.rules),
            ]
            return required.filter { engines?.contains($0.engine) ?? true }.map {
                .init(subject: subject.identity, engine: $0.engine, artifacts: $0.artifacts, rules: $0.rules)
            }
        }

        private func measured(
            _ subject: Lint.Check.Subject,
            bundle: Fleet.Source.Bundle,
            engines: Set<Lint.Check.Engine.ID>?,
            by execution: Lint.Check.Execution,
            with preparation: Fleet.Source.Preparation
        ) async -> [Lint.Check.Measurement] {
            let policy = Fleet.Source.Policy.current
            let profile = profile(of: bundle, for: subject, with: preparation)
            func unmeasured(_ code: Swift.String, _ detail: Swift.String) -> [Lint.Check.Measurement] {
                profile.engines.map {
                    .init(
                        engine: $0.id,
                        subject: subject,
                        rules: .init(active: $0.rules, applicable: []),
                        files: subject.governed.paths(of: .swift).map(\.description),
                        verdict: .unmeasured([.init(code: code, detail: detail)])
                    )
                }
            }
            guard preparation.verifiedProfiles.contains(bundle.token) else {
                return unmeasured("unverified-profile", bundle.token)
            }
            let configuration = preparation.location(of: "\(bundle.token)-source-linter-profile.json")
            guard Self.matches(file: configuration, digest: policy.linter(bundle: bundle, rules: bundle.rules).digest) else {
                return unmeasured("stale-configuration", configuration.description)
            }
            let digest: Lint.Check.Profile.Digest
            do throws(JSON.Error) {
                digest = try profile.digest
            } catch {
                return unmeasured("unwritable-profile", "\(bundle.token): \(error)")
            }
            guard preparation.profiles[bundle.token] == digest else {
                return unmeasured("stale-profile", bundle.token)
            }
            let sources = Self.files(root: subject.root)
            let root = Self.prefix(of: subject.root)
            let found = await execution.measure(subject, profile: profile, engines: engines)
            let measurements = Self.following(passing(found, root: root), root: root).map { measurement in
                let admitted =
                    measurement.engine.token == "swift-format"
                    ? measurement.admitting { path in
                        guard case .success(let bytes) = sources.read(Self.relative(path, to: root)) else { return nil }
                        return Swift.String(decoding: bytes, as: Swift.UTF8.self)
                    } : measurement
                return admitted.demoting { finding in
                    policy.reports(
                        warning: finding.diagnostic.identifier,
                        path: Self.file(of: finding),
                        root: subject.root
                    )
                }
            }
            do throws(Fleet.Error) {
                let current = try Fleet.Source.Workspace.subject(identity: subject.identity, root: subject.root)
                return current == subject ? measurements : unmeasured("source-changed", subject.identity)
            } catch {
                return unmeasured("source-changed", "\(error)")
            }
        }

        package static func staleness(
            of preparation: Fleet.Source.Preparation
        ) -> Lint.Check.Reason? {
            let policy = Fleet.Source.Policy.current
            guard preparation.policyRevision == policy.revision else {
                return .init(code: "stale-profile", detail: preparation.policyRevision.description)
            }
            let tools = [
                (preparation.format.executable, preparation.format.tool),
                (preparation.lint.executable, preparation.lint.tool.digest),
                (preparation.linter.executable, preparation.linter.tool.digest),
            ]
            guard
                tools.allSatisfy({ executable, digest in
                    File.Path(checking: executable).map { Self.matches(file: $0, digest: digest) } ?? false
                })
            else {
                return .init(code: "stale-tool", detail: preparation.directory.description)
            }
            guard
                Self.matches(
                    file: preparation.location(of: ".swift-format"),
                    digest: policy.format.document.digest
                ),
                Self.matches(
                    file: preparation.location(of: ".swiftlint.yml"),
                    digest: policy.lint.document.digest
                )
            else {
                return .init(code: "stale-configuration", detail: ".swift-format")
            }
            return nil
        }

        private static func unmeasuredReport(
            scope: Lint.Check.Report.Scope,
            reason: Lint.Check.Reason
        ) -> Lint.Check.Report {
            .init(
                scope: scope,
                profile: .init("stale"),
                commitment: .init(
                    subjects: [],
                    engines: [],
                    rules: [],
                    requirements: [],
                    predicates: [],
                    predicateRequirements: []
                ),
                subjects: [],
                references: [reason],
                measurements: [],
                artifacts: [],
                controls: []
            )
        }
    }

    extension Fleet.Source.Application {
        package static func measurer(
            of preparation: Fleet.Source.Preparation,
            bundle: Fleet.Source.Bundle
        ) -> Swift.String {
            let policy = Fleet.Source.Policy.current
            let rules = bundle.rules
            let text = [
                preparation.policyRevision.value,
                preparation.format.tool.hex,
                preparation.lint.tool.digest.hex,
                preparation.linter.tool.digest.hex,
                bundle.rawValue,
                policy.linter(bundle: bundle, rules: rules).digest.hex,
            ].joined(separator: "\u{0}")
            return NIST.FIPS.`180`.SHA256.digest([Byte](utf8: text)).hex
        }
    }

    extension Fleet.Source.Application {
        package static func following(
            _ measured: [Lint.Check.Measurement],
            root: Swift.String
        ) -> [Lint.Check.Measurement] {
            func place(_ finding: Lint.Check.Finding, rule: Swift.String) -> Swift.String {
                let location = finding.diagnostic.location
                return relative(file(of: finding), to: root) + "\u{0}" + "\(location.line.underlying)" + "\u{0}" + rule
            }
            let suppressed = Swift.Set(
                measured.filter { $0.engine.token == "swift-linter" }.flatMap(\.suppressions).map {
                    place($0, rule: $0.rule.token)
                }
            )
            guard !suppressed.isEmpty else { return measured }
            return measured.map { measurement in
                guard measurement.engine.token == "swiftlint" else { return measurement }
                return measurement.suppressing { finding in
                    guard let followed = Fleet::Fleet.Source.Policy.followedRules[finding.rule.token] else { return false }
                    return followed.contains { suppressed.contains(place(finding, rule: $0)) }
                }
            }
        }
    }

    extension Fleet.Source.Application {
        var upstream: Fleet.Repository.Standing.Upstream? {
            guard let standing, standing.fork else { return nil }
            return standing.upstream
        }

        func changes(_ before: [Byte], to after: [Byte]) -> Swift.Bool {
            guard let upstream else { return false }
            return !Fleet.Source.Surface.lost(
                from: [Swift.String(decoding: before, as: Swift.UTF8.self)],
                to: [Swift.String(decoding: after, as: Swift.UTF8.self)],
                in: upstream
            ).isEmpty
        }

        static func kept(rule: Swift.String) -> Swift.String {
            "the repair of '\(rule)' would remove or change a public declaration of the fork's upstream and was not applied"
        }

        package func passing(
            _ measurements: [Lint.Check.Measurement],
            root: Swift.String
        ) -> [Lint.Check.Measurement] {
            var pages: [Swift.String: Fleet.Source.Surface.Page] = [:]
            return measurements.map { measurement in
                let own = measurement.engine.token == "swift-linter"
                return measurement.suppressing { finding in
                    let location = finding.diagnostic.location
                    let relative = Self.relative(Self.file(of: finding), to: root)
                    if let upstream, upstream.kept.contains(relative) { return true }
                    let rule = measurement.engine.token == "swift-format" ? finding.diagnostic.identifier : finding.rule.token
                    if rule == "inclusive_language", Git.Path(rawValue: relative).map(Self.isGenerated) == true { return true }
                    let repeated = rule == "duplicate_imports"
                    let sugared = rule == "syntactic_sugar"
                    let judged =
                        own || Fleet.Source.Surface.Page.overriding.contains(rule) || Fleet.Source.Surface.Page.spelling.contains(rule)
                        || Fleet.Source.Surface.Page.conforming.contains(rule)
                    guard sugared || repeated || (upstream != nil && judged) else { return false }
                    guard let page = pages[relative] ?? Git.Path(rawValue: relative).flatMap({ Fleet.Source.Surface.Page.read($0, at: root) }) else { return false }
                    pages[relative] = page
                    let line = Swift.Int(clamping: location.line.underlying)
                    let column = Swift.Int(clamping: location.column.underlying)
                    if repeated, !page.imports.repeats(line: line) { return true }
                    if sugared, page.namesakes(line: line, column: column) { return true }
                    guard let upstream, judged else { return false }
                    return page.passes(rule: rule, line: line, column: column, in: upstream)
                }
            }
        }
    }
#endif
