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
    import Source_Execution
    import Source_Linter
    package import Source_Measurement
    package import Source_Profile
    import Source_Repair
    package import Source_Report
    import Source_Swift_Format
    import Thread

    extension Fleet.Source {
        package struct Application: Sendable {
            package let process: Fleet::Fleet.Source.Engine.Process
            package let standing: Fleet::Fleet.Repository.Standing?

            package let linter: Fleet::Fleet.Source.Engine.Driver

            let narrows: Swift.Bool

            init(
                process: Fleet::Fleet.Source.Engine.Process,
                standing: Fleet::Fleet.Repository.Standing? = nil,
                linter: Fleet::Fleet.Source.Engine.Driver? = nil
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
                    let workingDirectory: File.Path
                    do throws(File.Path.Error) {
                        workingDirectory = try File.Path(directory)
                    } catch {
                        return .init(
                            status: 127,
                            output: "",
                            diagnostics: "cannot execute \(executable): \(error)"
                        )
                    }
                    do throws(Process.Error) {
                        let output = try Process.Spawn.run(
                            .init(
                                executable: executable,
                                arguments: arguments,
                                environment: environment.isEmpty ? nil : environment,
                                stdin: .inherit,
                                stdout: .pipe,
                                stderr: .pipe,
                                directory: workingDirectory,
                                timeout: timeout
                            )
                        )
                        let status: Swift.Int32
                        switch output.status {
                        case .exited(let code): status = code
                        case .signaled(let signal), .stopped(let signal): status = 128 + signal
                        }
                        return .init(
                            status: status,
                            output: Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self),
                            diagnostics: Swift.String(
                                decoding: output.stderr ?? [],
                                as: Swift.UTF8.self
                            )
                        )
                    } catch {
                        return .init(
                            status: 127,
                            output: "",
                            diagnostics: "cannot execute \(executable): \(error)"
                        )
                    }
                }
            }
        }
    }

    extension Fleet.Source.Application {
        package func repair(
            subject: Fleet::Fleet.Source.Subject,
            bundle: Fleet.Source.Bundle,
            only: Swift.Set<Git.Path>? = nil,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Fleet.Source.Repaired {
            let binding = try Self.binding(of: subject)
            guard preparation.binding == .package(binding) else {
                throw .configuration("source preparation is for another subject than \(subject.identity)")
            }
            if let reason = Self.staleness(of: preparation) {
                throw .configuration("source preparation is stale: \(reason.code): \(reason.detail)")
            }
            let policy = Fleet.Source.Policy.current
            let format = Fleet::Fleet.Source.Engine.ID("swift-format")
            let profile = policy.profile(
                format: (
                    executable: preparation.format.executable, tool: preparation.format.tool,
                    configuration: preparation.location(of: policy.format.repair.path.description)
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
                repository: subject.repository.flatMap { Fleet.Repository.Coordinate($0) },
                repair: true,
                linterEnvironment: linterEnvironment(swiftFormat: preparation.format.executable)
            )
            guard let engine = profile.engines.first(where: { $0.id == format }) else {
                throw .configuration("the repair profile has no swift-format engine")
            }
            let driver = Fleet::Fleet.Source.Engine.Driver.format(process: process)
            let execution: Fleet::Fleet.Source.Execution
            do throws(Fleet::Fleet.Source.Execution.Error) {
                execution = try .init(drivers: [driver])
            } catch {
                throw .configuration("cannot register the swift-format engine: \(error)")
            }

            let measured = try Self.only(await execution.measure(subject, profile: profile, engines: [format]))
            let findings: [Fleet::Fleet.Source.Finding]
            switch measured.verdict {
            case .clean, .notRequested: return .init(rewritten: [], declined: [])
            case .unmeasured(let reasons): throw .process("swift-format did not measure: \(Self.text(reasons))")
            case .findings(let found): findings = found
            }

            let prefix = subject.root.hasSuffix("/") ? subject.root : subject.root + "/"
            let proposal = await driver.repair(subject.governed, engine)
            var proposed: [Git.Path: [Swift.UInt8]] = [:]
            for edit in proposal.edits where edit.path.hasPrefix(prefix) {
                guard let path = Git.Path(rawValue: Swift.String(edit.path.dropFirst(prefix.count))),
                    only?.contains(path) ?? true
                else { continue }
                proposed[path] = edit.replacement
            }
            var declined: [Swift.String: Swift.String] = [:]
            for refusal in proposal.refusals {
                let file = refusal.detail.hasPrefix(prefix) ? Swift.String(refusal.detail.dropFirst(prefix.count)) : refusal.detail
                guard only.map({ only in Git.Path(rawValue: file).map(only.contains) ?? false }) ?? true else { continue }
                declined[file] = "swift-format could not rewrite it: \(refusal.code)"
            }

            let files = Self.files(root: subject.root)
            var originals: [Git.Path: [Swift.UInt8]] = [:]
            for path in subject.paths(of: .swift) {
                switch files.read(path.description) {
                case .success(let contents): originals[path] = contents
                case .failure(let reason): throw .filesystem("cannot read \(path): \(reason.detail)")
                }
            }
            for path in proposed.keys where upstream?.kept.contains(path.description) == true || Self.isGenerated(path) {
                proposed[path] = nil
            }
            for (path, replacement) in proposed where originals[path] == replacement {
                proposed[path] = nil
            }
            for (path, replacement) in proposed
            where !Self.parses(replacement) && (originals[path].map(Self.parses) ?? true) {
                proposed[path] = nil
                declined[path.description] = Self.unparsed(rule: "swift-format", file: path)
            }
            for (path, replacement) in proposed
            where Fleet.Source.Literals.altered(originals[path] ?? [], to: replacement) {
                proposed[path] = nil
                declined[path.description] = Self.altering(rule: "swift-format")
            }
            for (path, replacement) in proposed where changes(originals[path], to: replacement) {
                proposed[path] = nil
                declined[path.description] = Self.kept(rule: "swift-format")
            }
            guard !proposed.isEmpty else {
                return .init(rewritten: [], declined: declined.map { .init(file: $0.key, reason: $0.value) })
            }

            let scratch = preparation.directory[directory: File.Path.Component(unchecked: "repair")]
            defer {
                do throws(File.System.Delete.Error) {
                    if scratch.stat.exists { try scratch.delete.recursive() }
                } catch {}
            }
            var staged = originals.merging(proposed, uniquingKeysWith: { _, replacement in replacement })
            var remeasured = try await Self.measure(
                staged,
                in: scratch,
                as: subject,
                profile: profile,
                execution: execution
            )
            let leftover = Self.unrepaired(in: remeasured, prefix: prefix).intersection(proposed.keys)
            if !leftover.isEmpty {
                for path in leftover {
                    proposed[path] = nil
                    staged[path] = originals[path]
                    declined[path.description] = "its rewrite still has findings under the repair configuration"
                }
                guard !proposed.isEmpty else {
                    return .init(rewritten: [], declined: declined.map { .init(file: $0.key, reason: $0.value) })
                }
                remeasured = try await Self.measure(
                    staged,
                    in: scratch,
                    as: subject,
                    profile: profile,
                    execution: execution
                )
            }

            let rule = Fleet::Fleet.Source.Check.ID(engine: format, token: "format")
            let planned = Fleet::Fleet.Source.Measurement(
                engine: measured.engine,
                subject: measured.subject,
                rules: .init(active: measured.rules.active, applicable: measured.rules.applicable),
                files: measured.files,
                observations: measured.observations,
                suppressions: measured.suppressions,
                repairs: proposed.keys.map { path in
                    .init(
                        file: prefix + path.description,
                        rule: rule,
                        disposition: .edits([
                            .rewrite(
                                path: prefix + path.description,
                                contents: Swift.String(decoding: proposed[path] ?? [], as: Swift.UTF8.self)
                            )
                        ])
                    )
                },
                controls: measured.controls,
                verdict: .findings(
                    findings.map { finding in
                        guard let file = finding.diagnostic.location.file.path?.string, file.hasPrefix(prefix),
                            Git.Path(rawValue: Swift.String(file.dropFirst(prefix.count))).flatMap({ proposed[$0] }) != nil
                        else { return finding }
                        return .init(rule: finding.rule, diagnostic: finding.diagnostic, repair: .automatic)
                    }
                )
            )
            let sources = Fleet::Fleet.Source.Files.digest(
                originals.map { path, contents in .init(path: path, contents: contents) }
            )
            let digest = try Self.digest(of: profile)
            let plan: Fleet::Fleet.Source.Repair.Plan
            do throws(Fleet::Fleet.Source.Reason) {
                plan = try Fleet::Fleet.Source.Repair.Staging(
                    subject: subject,
                    profile: digest,
                    sources: sources,
                    measurements: [planned],
                    fileSystem: files
                ).finish(remeasured: [remeasured])
            } catch {
                throw .process("source repair could not be staged: \(error.code): \(error.detail)")
            }
            guard plan.refusals.isEmpty else {
                throw .process("source repair refused: \(Self.text(plan.refusals.map(\.reason)))")
            }
            let applied = Fleet::Fleet.Source.Repair.Transaction().apply([
                .init(plan: plan, subject: binding, profile: digest, sources: sources, files: files)
            ])
            if case .failure(let reason) = applied {
                throw .filesystem("source repair was not applied: \(reason.code): \(reason.detail)")
            }
            return .init(
                rewritten: proposed.keys.map(\.description),
                declined: declined.map { .init(file: $0.key, reason: $0.value) },
                repairs: proposed.keys.sorted().map { path in
                    .init(
                        rule: "swift-format",
                        file: path,
                        lines: Fleet.Source.Repaired.Repair.lines(before: originals[path], after: proposed[path])
                    )
                }
            )
        }
    }

    extension Fleet.Source.Application {
        static func binding(
            of subject: Fleet::Fleet.Source.Subject
        ) throws(Fleet.Error) -> Fleet::Fleet.Source.Subject.Binding {
            do throws(JSON.Error) { return try subject.binding } catch {
                throw .configuration("source subject \(subject.identity) is not written as JSON: \(error)")
            }
        }

        static func digest(
            of profile: Fleet::Fleet.Source.Profile
        ) throws(Fleet.Error) -> Fleet::Fleet.Source.Profile.Digest {
            do throws(JSON.Error) { return try profile.digest } catch {
                throw .configuration("the source profile is not written as JSON: \(error)")
            }
        }

        private static func measure(
            _ contents: [Git.Path: [Swift.UInt8]],
            in scratch: File.Directory,
            as subject: Fleet::Fleet.Source.Subject,
            profile: Fleet::Fleet.Source.Profile,
            execution: Fleet::Fleet.Source.Execution
        ) async throws(Fleet.Error) -> Fleet::Fleet.Source.Measurement {
            do throws(Either<Thread::Thread.Pool.Error, File.System.Delete.Error>) {
                if scratch.stat.exists { try await scratch.delete.recursive(on: .shared) }
            } catch { throw .filesystem("cannot clear \(scratch): \(error)") }
            let files = files(root: scratch.description)
            for (path, bytes) in contents {
                if case .failure(let reason) = files.write(path.description, bytes) {
                    throw .filesystem("cannot stage \(path): \(reason.detail)")
                }
            }
            let copy = Fleet::Fleet.Source.Subject(
                identity: subject.identity,
                root: scratch.description,
                artifacts: subject.artifacts.map { artifact in
                    .init(
                        path: artifact.path,
                        kind: artifact.kind,
                        purpose: artifact.purpose,
                        provenance: artifact.provenance,
                        digest: .init(
                            NIST.FIPS.`180`.SHA256.digest((contents[artifact.path] ?? []).map(Byte.init(_:))).hex
                        )
                    )
                }
            )
            let measured = try only(
                await execution.measure(copy, profile: profile, engines: Swift.Set(profile.engines.map(\.id)))
                    .filter { $0.engine.token == "swift-format" }
            )
            if case .unmeasured(let reasons) = measured.verdict {
                throw .process("swift-format did not measure the staged repair: \(text(reasons))")
            }
            return relocated(measured, from: scratch.description, to: subject)
        }

        static func relocated(
            _ measurement: Fleet::Fleet.Source.Measurement,
            from scratch: Swift.String,
            to subject: Fleet::Fleet.Source.Subject
        ) -> Fleet::Fleet.Source.Measurement {
            let from = scratch.hasSuffix("/") ? scratch : scratch + "/"
            let to = subject.root.hasSuffix("/") ? subject.root : subject.root + "/"
            func moved(_ text: Swift.String) -> Swift.String {
                text.hasPrefix(from) ? to + text.dropFirst(from.count) : text
            }
            func moved(_ path: File.Path) -> File.Path? {
                do throws(File.Path.Error) { return try File.Path(moved(path.string)) } catch { return nil }
            }
            func moved(_ finding: Fleet::Fleet.Source.Finding) -> Fleet::Fleet.Source.Finding {
                let location = finding.diagnostic.location
                let repair: Fleet::Fleet.Source.Repair.Capability =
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
            let verdict: Fleet::Fleet.Source.Measurement.Verdict =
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
                    let disposition: Fleet::Fleet.Source.Repair.Evidence.Disposition =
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
            in measurement: Fleet::Fleet.Source.Measurement,
            prefix: Swift.String
        ) -> Swift.Set<Git.Path> {
            guard case .findings(let findings) = measurement.verdict else { return [] }
            return Swift.Set(
                findings.compactMap { finding in
                    guard let file = finding.diagnostic.location.file.path?.string, file.hasPrefix(prefix) else { return nil }
                    return Git.Path(rawValue: Swift.String(file.dropFirst(prefix.count)))
                }
            )
        }

        private static func only(
            _ measurements: [Fleet::Fleet.Source.Measurement]
        ) throws(Fleet.Error) -> Fleet::Fleet.Source.Measurement {
            guard measurements.count == 1, let measurement = measurements.first else {
                throw .process("swift-format returned \(measurements.count) measurements, expected one")
            }
            return measurement
        }

        private static func text(_ reasons: [Fleet::Fleet.Source.Reason]) -> Swift.String {
            reasons.map { "\($0.code): \($0.detail)" }.joined(separator: "; ")
        }

        static func files(root: Swift.String) -> Fleet::Fleet.Source.Repair.Disk {
            @Sendable func file(_ text: Swift.String) -> Result<File, Fleet::Fleet.Source.Reason> {
                guard !text.isEmpty, !text.hasPrefix("/"), !text.split(separator: "/").contains("..") else {
                    return .failure(.init(code: "path-escape", detail: text))
                }
                do throws(File.Path.Error) {
                    return .success(File(try File.Path(root) / File.Path(text)))
                } catch {
                    return .failure(.init(code: "invalid-path", detail: text))
                }
            }
            @Sendable func write(_ text: Swift.String, _ contents: [Swift.UInt8]) -> Result<Void, Fleet::Fleet.Source.Reason> {
                switch file(text) {
                case .failure(let reason): return .failure(reason)

                case .success(let file):
                    do throws(File.System.Create.Directory.Error) {
                        if let parent = file.path.parent {
                            try File.System.Create.Directory.create(at: parent, intermediates: true ? .created : .required)
                        }
                    } catch {
                        return .failure(.init(code: "write", detail: "\(text): \(error)"))
                    }
                    do throws(File.System.Write.Atomic.Error) {
                        try file.write.atomic(contentsOf: contents.map(Byte.init(_:)))
                        return .success(())
                    } catch {
                        return .failure(.init(code: "write", detail: "\(text): \(error)"))
                    }
                }
            }
            return .init(
                exists: { path in
                    if case .success(let file) = file(path) { return file.stat.exists }
                    return false
                },
                read: { path in
                    switch file(path) {
                    case .failure(let reason): return .failure(reason)

                    case .success(let file):
                        do throws(Either<File.System.Read.Full.Error, Never>) {
                            return .success(
                                try File.System.Read.Full.read(from: file.path) { span in
                                    var result: [Swift.UInt8] = []
                                    result.reserveCapacity(span.count)
                                    for index in span.indices { result.append(span[index].bitPattern) }
                                    return result
                                }
                            )
                        } catch {
                            return .failure(.init(code: "read", detail: "\(path): \(error)"))
                        }
                    }
                },
                write: write,
                move: { from, to in
                    switch (file(from), file(to)) {
                    case (.failure(let reason), _), (_, .failure(let reason)): return .failure(reason)

                    case (.success(let source), .success(let destination)):
                        do throws(File.System.Create.Directory.Error) {
                            if let parent = destination.path.parent {
                                try File.System.Create.Directory.create(at: parent, intermediates: true ? .created : .required)
                            }
                        } catch {
                            return .failure(.init(code: "move", detail: "\(to): \(error)"))
                        }
                        do throws(File.System.Move.Error) {
                            try File.System.Move.move(from: source.path, to: destination.path)
                            return .success(())
                        } catch {
                            return .failure(.init(code: "move", detail: "\(from): \(error)"))
                        }
                    }
                },
                delete: { path in
                    switch file(path) {
                    case .failure(let reason): return .failure(reason)

                    case .success(let file):
                        do throws(File.System.Delete.Error) {
                            try File.System.Delete.delete(at: file.path)
                            return .success(())
                        } catch {
                            return .failure(.init(code: "delete", detail: "\(path): \(error)"))
                        }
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
            guard let text else { return nil }
            do throws(File.Path.Error) {
                let path = try File.Path(text)
                return path.isAbsolute ? path : nil
            } catch {
                return nil
            }
        }
    }

    extension Fleet.Source.Application {
        package func rules(
            subject: Fleet::Fleet.Source.Subject,
            bundle: Fleet.Source.Bundle,
            kinds: [Fleet.Source.Kind] = [],
            brief: Swift.Bool = false,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Swift.String {
            guard preparation.binding == .package(try Self.binding(of: subject)) else {
                throw .configuration("source preparation is for another subject than \(subject.identity)")
            }
            if let reason = Self.staleness(of: preparation) {
                throw .configuration("source preparation is stale: \(reason.code): \(reason.detail)")
            }
            var environment = linterEnvironment(swiftFormat: preparation.format.executable)
            if let repository = subject.repository.flatMap({ Fleet.Repository.Coordinate($0) }) {
                environment[Fleet.Repository.Coordinate.variable] = repository.description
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
            subject: Fleet.Source.Subject,
            evidence: [Fleet.Source.Artifact.Evidence]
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
            var artifacts: [Fleet.Source.Artifact] = []
            var evidence: [Fleet.Source.Artifact.Evidence] = []
            for entry in declared {
                let declaration = entry.artifact
                let path = entry.path
                let component: File.Path.Component
                do throws(File.Path.Component.Error) { component = try .init(path.description) } catch {
                    throw .configuration("invalid source configuration artifact path \(path): \(error)")
                }
                let file = directory[file: component]
                let actual: Fleet.Source.Profile.Digest
                let readReason: Fleet.Source.Reason?
                do throws(Fleet.Error) {
                    actual = try Self.digest(file: file.path)
                    readReason = nil
                } catch {
                    actual = .init("unreadable")
                    readReason = .init(code: "configuration-read", detail: "\(error)")
                }
                let artifact = Fleet.Source.Artifact(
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
                let expected = Fleet.Source.Artifact.Identity(
                    digest: .init(declaration.digest.hex),
                    schema: .init(declaration.schema)
                )
                let measured = Fleet.Source.Artifact.Identity(
                    digest: .init(actual.hex),
                    schema: .init(schema.token)
                )
                let verdict: Fleet.Source.Artifact.Verdict =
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
        ) -> (token: Swift.String, reason: Fleet.Source.Reason?) {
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
            if expected.hasPrefix("swiftlint:") {
                return (expected, nil)
            }
            let document: JSON
            do throws(JSON.Error) { document = try JSON.parse(contents) } catch {
                return ("malformed", .init(code: "configuration-schema", detail: "\(error)"))
            }
            guard let object = document.dictionary else {
                return ("malformed", .init(code: "configuration-schema", detail: file.description))
            }
            let prefix: Swift.String
            let key: Swift.String
            if expected.hasPrefix("swift-format:") {
                prefix = "swift-format:"
                key = "version"
            } else {
                prefix = "swift-linter-profile:"
                key = "schema"
            }
            guard let value = object[key] else {
                return ("malformed", .init(code: "configuration-schema", detail: file.description))
            }
            let version: Swift.Int
            do throws(JSON.Error) { version = try Swift.Int(json: value) } catch {
                return ("malformed", .init(code: "configuration-schema", detail: "\(error)"))
            }
            return (prefix + version.description, nil)
        }
    }

    extension Fleet.Source.Application {
        static var baked: Fleet::Fleet.Source.Engine.Driver {
            .linter(bundles: Fleet.Source.Bundle.bundles, generated: { Self.generated(in: $0) })
        }

        func linter(only: Swift.Set<Git.Path>?) -> Fleet::Fleet.Source.Engine.Driver {
            guard narrows, let only else { return linter }
            return .linter(
                bundles: Fleet.Source.Bundle.bundles,
                generated: { Self.generated(in: $0).union(Self.unlinted(in: $0, only: only)) }
            )
        }

        package static func unlinted(in subject: Fleet::Fleet.Source.Subject, only: Swift.Set<Git.Path>) -> Swift.Set<Git.Path> {
            Swift.Set(
                subject.governed.paths(of: .swift).filter { path in
                    let name = path.components.last ?? ""
                    return !only.contains(path) && !(name.hasPrefix("Package") && name.hasSuffix(".swift"))
                }
            )
        }
    }

    extension Fleet.Source.Application {
        package static func generated(in subject: Fleet::Fleet.Source.Subject) -> Swift.Set<Git.Path> {
            var generated: Swift.Set<Git.Path> = []
            for path in subject.paths(of: .swift) {
                let absolute = subject.root.hasSuffix("/") ? subject.root + path.description : subject.root + "/" + path.description
                let parsed: File.Path
                do { parsed = try File.Path(absolute) } catch { continue }
                let bytes: [Swift.UInt8]
                do throws(Either<File.System.Read.Full.Error, Never>) {
                    bytes = try File.System.Read.Full.read(from: parsed) { span in
                        var result: [Swift.UInt8] = []
                        result.reserveCapacity(span.count)
                        for index in span.indices { result.append(Swift.UInt8(bitPattern: span[index])) }
                        return result
                    }
                } catch { continue }
                if Fleet::Fleet.Source.Subject.isGenerated(bytes) { generated.insert(path) }
            }
            return generated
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
            subject: Fleet::Fleet.Source.Subject,
            bundle: Fleet.Source.Bundle,
            engines: Set<Fleet::Fleet.Source.Engine.ID>? = nil,
            jobs: Swift.Int? = nil,
            only: Swift.Set<Git.Path>? = nil,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Fleet::Fleet.Source.Report {
            let scope: Fleet::Fleet.Source.Report.Scope = engines == nil ? .workspace : .partial
            guard preparation.binding == .package(try Self.binding(of: subject)) else {
                return Self.unmeasuredReport(
                    scope: scope,
                    reason: .init(code: "stale-subject", detail: subject.identity)
                )
            }
            return try await measure(
                entries: [(bundle: bundle, subject: subject)],
                scope: scope,
                engines: engines,
                jobs: jobs,
                references: [],
                only: only,
                preparation: preparation
            )
        }

        private func measure(
            entries: [(bundle: Fleet.Source.Bundle, subject: Fleet::Fleet.Source.Subject)],
            scope: Fleet::Fleet.Source.Report.Scope,
            engines: Set<Fleet::Fleet.Source.Engine.ID>?,
            jobs: Swift.Int?,
            references: [Fleet::Fleet.Source.Reason],
            only: Swift.Set<Git.Path>? = nil,
            preparation: Fleet.Source.Preparation
        ) async throws(Fleet.Error) -> Fleet::Fleet.Source.Report {
            let policy = Fleet.Source.Policy.current
            if let reason = Self.staleness(of: preparation) {
                return Self.unmeasuredReport(scope: scope, reason: reason)
            }

            let execution: Fleet::Fleet.Source.Execution
            do throws(Fleet::Fleet.Source.Execution.Error) {
                execution = try .init(process: process, linter: linter(only: only))
            } catch {
                throw .configuration("cannot register source engines: \(error)")
            }
            var subjects = entries.map(\.subject)
            let configuration = try Self.configuration(policy: policy, preparation: preparation)
            subjects.append(configuration.subject)
            var requirements: [Fleet::Fleet.Source.Report.Commitment.Requirement] = []
            for entry in entries {
                let bundle = entry.bundle
                let artifacts = entry.subject.governed.paths(of: .swift)
                let skipped = only.map { Self.unlinted(in: entry.subject, only: $0) } ?? []
                let linted = entry.subject.governed.linted(generated: Self.generated(in: entry.subject).union(skipped))
                for engine in policy.requiredEngines where engines?.contains(engine) ?? true {
                    let rules: [Fleet::Fleet.Source.Check.ID]
                    switch engine.token {
                    case "swift-format":
                        rules = [.init(engine: engine, token: "format")]

                    case "swiftlint":
                        rules = policy.lint.rules

                    case "swift-linter":
                        rules = bundle.rules

                    default:
                        rules = []
                    }
                    requirements.append(
                        .init(
                            subject: entry.subject.identity,
                            engine: engine,
                            artifacts: engine.token == "swift-linter" ? linted : artifacts,
                            rules: rules
                        )
                    )
                }
            }
            let measuredBySubject: [[Fleet::Fleet.Source.Measurement]] = await Async.Fanout(
                jobs: Cardinal(Swift.UInt(clamping: jobs ?? 1))
            ).map(entries) { entry in
                let subject = entry.subject
                let bundle = entry.bundle
                let rules = bundle.rules
                let linterConfiguration =
                    preparation.location(of: "\(bundle.rawValue)-source-linter-profile.json")
                let linterArtifact = policy.linter(bundle: bundle, rules: rules)
                guard preparation.verifiedProfiles.contains(bundle.rawValue) else {
                    return policy.requiredEngines.map {
                        .init(
                            engine: $0,
                            subject: subject,
                            rules: .init(active: [], applicable: []),
                            files: subject.governed.paths(of: .swift).map(\.description),
                            verdict: .unmeasured([
                                .init(code: "unverified-profile", detail: bundle.rawValue)
                            ])
                        )
                    }
                }
                guard Self.matches(file: linterConfiguration, digest: linterArtifact.digest) else {
                    return policy.requiredEngines.map {
                        .init(
                            engine: $0,
                            subject: subject,
                            rules: .init(active: [], applicable: []),
                            files: subject.governed.paths(of: .swift).map(\.description),
                            verdict: .unmeasured([
                                .init(code: "stale-configuration", detail: linterConfiguration.description)
                            ])
                        )
                    }
                }
                let profile = policy.profile(
                    format: (executable: preparation.format.executable, tool: preparation.format.tool, configuration: preparation.location(of: ".swift-format")),
                    lint: (executable: preparation.lint.executable, tool: preparation.lint.tool.digest, configuration: preparation.location(of: ".swiftlint.yml")),
                    linter: (executable: preparation.linter.executable, tool: preparation.linter.tool.digest, configuration: linterConfiguration),
                    bundle: bundle,
                    linterRules: rules,
                    repository: subject.repository.flatMap { Fleet.Repository.Coordinate($0) },
                    linterEnvironment: linterEnvironment(swiftFormat: preparation.format.executable)
                )
                let digest: Fleet::Fleet.Source.Profile.Digest
                do throws(JSON.Error) {
                    digest = try profile.digest
                } catch {
                    return profile.engines.map {
                        .init(
                            engine: $0.id,
                            subject: subject,
                            rules: .init(active: $0.rules, applicable: []),
                            files: subject.governed.paths(of: .swift).map(\.description),
                            verdict: .unmeasured([.init(code: "unwritable-profile", detail: "\(bundle.rawValue): \(error)")])
                        )
                    }
                }
                guard preparation.profiles[bundle.rawValue] == digest else {
                    return profile.engines.map {
                        .init(
                            engine: $0.id,
                            subject: subject,
                            rules: .init(active: $0.rules, applicable: []),
                            files: subject.governed.paths(of: .swift).map(\.description),
                            verdict: .unmeasured([.init(code: "stale-profile", detail: bundle.rawValue)]
                            )
                        )
                    }
                }
                let sources = Self.files(root: subject.root)
                let root = subject.root.hasSuffix("/") ? subject.root : subject.root + "/"
                let found = await execution.measure(subject, profile: profile, engines: engines)
                let measured = Self.following(passing(found, root: root), root: root)
                    .map { measurement in
                        guard measurement.engine.token == "swift-format" else { return measurement }
                        return measurement.admitting { path in
                            let relative = path.hasPrefix(root) ? Swift.String(path.dropFirst(root.count)) : path
                            guard case .success(let bytes) = sources.read(relative) else { return nil }
                            return Swift.String(decoding: bytes, as: Swift.UTF8.self)
                        }
                    }
                    .map { measurement in
                        measurement.demoting { finding in
                            policy.reports(
                                warning: finding.diagnostic.identifier,
                                path: finding.diagnostic.location.file.path?.string ?? finding.diagnostic.location.file.id,
                                root: subject.root
                            )
                        }
                    }
                let current: Fleet::Fleet.Source.Subject
                do throws(Fleet.Error) {
                    current = try Fleet.Source.Workspace.subject(
                        identity: subject.identity,
                        root: subject.root
                    )
                } catch {
                    return profile.engines.map {
                        .init(
                            engine: $0.id,
                            subject: subject,
                            rules: .init(active: $0.rules, applicable: []),
                            files: subject.governed.paths(of: .swift).map(\.description),
                            verdict: .unmeasured([
                                .init(code: "source-changed", detail: "\(error)")
                            ])
                        )
                    }
                }
                guard current == subject else {
                    return profile.engines.map {
                        .init(
                            engine: $0.id,
                            subject: subject,
                            rules: .init(active: $0.rules, applicable: []),
                            files: subject.governed.paths(of: .swift).map(\.description),
                            verdict: .unmeasured([
                                .init(code: "source-changed", detail: subject.identity)
                            ])
                        )
                    }
                }
                return measured
            }
            let measurements = measuredBySubject.flatMap { $0 }
            var controlIdentities: Swift.Set<Swift.String> = []
            let controlEvidence = measurements.flatMap(\.controls).filter {
                controlIdentities.insert($0.identity).inserted
            }
            let controlsByRule = Swift.Dictionary(grouping: controlEvidence, by: \.rule)
            let profileBytes = preparation.profiles.keys.sorted()
                .compactMap { preparation.profiles[$0]?.hex }
                .joined(separator: ":").utf8.map(Byte.init(_:))
            let digest = Fleet::Fleet.Source.Profile.Digest(NIST.FIPS.`180`.SHA256.digest(profileBytes).hex)
            return .init(
                scope: scope,
                profile: digest,
                commitment: .init(
                    subjects: subjects,
                    engines: policy.requiredEngines.map {
                        let controlPolicy: Fleet::Fleet.Source.Report.Commitment.Engine.Controls =
                            switch $0.token {
                            case "swift-format", "swiftlint":
                                .transitionalExternal

                            default:
                                .required
                            }
                        return .init(
                            id: $0,
                            artifactKinds: [.swift],
                            controlPolicy: controlPolicy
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
                subjects: subjects,
                references: references,
                measurements: measurements,
                artifacts: configuration.evidence,
                controls: controlEvidence
            )
        }

        package static func staleness(
            of preparation: Fleet.Source.Preparation
        ) -> Fleet::Fleet.Source.Reason? {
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
            scope: Fleet::Fleet.Source.Report.Scope,
            reason: Fleet::Fleet.Source.Reason
        ) -> Fleet::Fleet.Source.Report {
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
            return NIST.FIPS.`180`.SHA256.digest(Swift.Array(text.utf8).map(Byte.init(_:))).hex
        }
    }

    extension Fleet.Source.Application {
        package static func following(
            _ measured: [Fleet::Fleet.Source.Measurement],
            root: Swift.String
        ) -> [Fleet::Fleet.Source.Measurement] {
            func place(_ finding: Fleet::Fleet.Source.Finding, rule: Swift.String) -> Swift.String {
                let location = finding.diagnostic.location
                let path = location.file.path?.string ?? location.file.id
                let relative = path.hasPrefix(root) ? Swift.String(path.dropFirst(root.count)) : path
                return relative + "\u{0}" + "\(location.line.underlying)" + "\u{0}" + rule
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

        func changes(_ before: [Swift.UInt8]?, to after: [Swift.UInt8]) -> Swift.Bool {
            guard let upstream, let before else { return false }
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
            _ measurements: [Fleet.Source.Measurement],
            root: Swift.String
        ) -> [Fleet.Source.Measurement] {
            var pages: [Swift.String: Fleet.Source.Surface.Page] = [:]
            return measurements.map { measurement in
                let own = measurement.engine.token == "swift-linter"
                return measurement.suppressing { finding in
                    let location = finding.diagnostic.location
                    let path = location.file.path?.string ?? location.file.id
                    let relative = path.hasPrefix(root) ? Swift.String(path.dropFirst(root.count)) : path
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
                    let line = Swift.Int(location.line.underlying)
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
