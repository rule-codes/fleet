#if Command
    import Byte
    import File_System
    import Git
    import Fleet
    import Fleet_Source_Policy
    import Fleet_Source_Profile
    import Lint_Check
    import Lint_Check_Repair
    import Lint_Check_Report
    import Testing

    @testable import Fleet_Source

    private func renderedConfigurationPreparation(
        root: Swift.String
    ) throws(Fixture.Fault) -> Fleet.Source.Preparation {
        do {
            let policy = Fleet.Source.Policy.current
            try Fixture.createDirectory(root)
            try Fixture.write(
                bytes: [Byte](utf8: policy.format.document.contents),
                to: Fixture.join(root, policy.format.document.path.description)
            )
            try Fixture.write(
                bytes: [Byte](utf8: policy.lint.document.contents),
                to: Fixture.join(root, policy.lint.document.path.description)
            )
            for bundle in policy.bundles {
                let artifact = policy.linter(
                    bundle: bundle,
                    rules: bundle.rules
                )
                try Fixture.write(
                    bytes: [Byte](utf8: artifact.contents),
                    to: Fixture.join(root, "\(bundle.token)-\(artifact.path.description)")
                )
            }
            return Fleet.Source.Preparation(
                policyRevision: policy.revision,
                binding: .package(
                    .init(identity: "rule-codes/example@revision", digest: NIST.FIPS.`180`.SHA256.digest([]))
                ),
                format: .init(executable: "/tools/swift-format", tool: .init("format-tool")),
                lint: .init(executable: "/tools/swiftlint", tool: .init(origin: .published(asset: "swiftlint"), digest: .init("swiftlint-tool"))),
                linter: .init(executable: "/tools/swift-linter", tool: .init(origin: .published(asset: "swift-linter-macos-arm64"), digest: .init("linter-tool"))),
                directory: try File.Directory(validating: root),
                profiles: [:],
                verifiedProfiles: []
            )
        } catch {
            throw Fixture.Fault(error)
        }
    }

    private func measuredSourceSubject(identity: Swift.String) -> Lint.Check.Subject {
        .init(
            identity: identity,
            root: "/subjects/\(identity)",
            artifacts: [
                .init(
                    path: "Sources/Example/Example.swift",
                    kind: .swift,
                    purpose: .governedSource,
                    provenance: .authored,
                    digest: .init("source-digest")
                )
            ]
        )
    }

    private func configurationReport(
        configuration: (subject: Lint.Check.Subject, evidence: [Lint.Check.Artifact.Evidence]),
        measured: [Lint.Check.Subject]
    ) -> Lint.Check.Report {
        let policy = Fleet.Source.Policy.current
        let format = Lint.Check.Rule.ID(engine: .init("swift-format"), token: "format")
        let requirements: [Lint.Check.Report.Commitment.Requirement] = measured.map {
            .init(
                subject: $0.identity,
                engine: format.engine,
                artifacts: $0.paths(of: .swift),
                rules: [format]
            )
        }
        let measurements: [Lint.Check.Measurement] = measured.map { subject in
            let files = subject.paths(of: .swift).map { subject.root + "/" + $0.description }.sorted()
            return .init(
                engine: format.engine,
                subject: subject,
                rules: .init(active: [format], applicable: [format]),
                files: files,
                observations: files.map {
                    .init(file: $0, rule: format, applicable: true, coverage: .measured)
                },
                verdict: .clean
            )
        }
        let subjects = measured + [configuration.subject]
        let commitment = Lint.Check.Report.Commitment(
            subjects: subjects,
            engines: [
                .init(id: format.engine, artifactKinds: [.swift], controlPolicy: .transitionalExternal),
                .init(id: policy.configuration.engine, artifactKinds: [.configuration]),
            ],
            rules: [
                .init(id: format, controls: []),
                .init(id: policy.configuration.predicate, controls: []),
            ],
            requirements: requirements,
            predicates: [
                .init(id: policy.configuration.predicate, artifactKinds: [.configuration])
            ],
            predicateRequirements: [
                .init(
                    subject: configuration.subject.identity,
                    artifacts: configuration.subject.artifacts.map { $0.path },
                    predicates: [policy.configuration.predicate]
                )
            ]
        )
        return .init(
            scope: .workspace,
            profile: .init("profile-digest"),
            commitment: commitment,
            subjects: subjects,
            references: [],
            measurements: measurements,
            artifacts: configuration.evidence,
            controls: []
        )
    }

    @Test(.tested)
    func `Generated source configuration is owned by the subject that carries it`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        defer { try? Fixture.remove(root) }
        let preparation = try renderedConfigurationPreparation(root: root)

        let configuration = try Fleet.Source.Application.configuration(
            policy: .current,
            preparation: preparation
        )

        #expect(configuration.subject.identity == "control:source-profile")
        #expect(!configuration.subject.artifacts.isEmpty)
        for artifact in configuration.subject.artifacts {
            guard case .generated(let binding) = artifact.provenance else {
                Issue.record("expected generated provenance for \(artifact.path)")
                continue
            }
            #expect(binding.owner.identity == configuration.subject.identity)
        }
        #expect(configuration.evidence.allSatisfy { $0.subject == configuration.subject.identity })
    }

    @Test(.tested)
    func `Package scope source report with generated configuration is complete and clean`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        defer { try? Fixture.remove(root) }
        let preparation = try renderedConfigurationPreparation(root: root)
        let configuration = try Fleet.Source.Application.configuration(
            policy: .current,
            preparation: preparation
        )

        let report = configurationReport(
            configuration: configuration,
            measured: [measuredSourceSubject(identity: "rule-codes/example@revision")]
        )

        #expect(throws: Never.self) {
            try Lint.Check.Report.Complete(report, expected: report.commitment)
        }
        #expect(Lint.Check.Report.Status(report, expected: report.commitment) == .clean)
    }

    @Test(.tested)
    func `Workspace scope source report with a control row and generated configuration is complete and clean`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        defer { try? Fixture.remove(root) }
        let preparation = try renderedConfigurationPreparation(root: root)
        let configuration = try Fleet.Source.Application.configuration(
            policy: .current,
            preparation: preparation
        )

        let report = configurationReport(
            configuration: configuration,
            measured: [
                measuredSourceSubject(identity: "rule-codes/example"),
                measuredSourceSubject(identity: "control:continuous-integration"),
            ]
        )

        #expect(throws: Never.self) {
            try Lint.Check.Report.Complete(report, expected: report.commitment)
        }
        #expect(Lint.Check.Report.Status(report, expected: report.commitment) == .clean)
    }

    @Test(.tested)
    func `Source report whose generated configuration names an absent owner is unmeasured`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        defer { try? Fixture.remove(root) }
        let preparation = try renderedConfigurationPreparation(root: root)
        let configuration = try Fleet.Source.Application.configuration(
            policy: .current,
            preparation: preparation
        )
        let orphaned = configuration.subject.artifacts.map { artifact -> Lint.Check.Artifact in
            guard case .generated(let binding) = artifact.provenance else { return artifact }
            return .init(
                path: artifact.path,
                kind: artifact.kind,
                purpose: artifact.purpose,
                provenance: .generated(
                    .init(
                        owner: .init("control:absent-owner"),
                        input: binding.input,
                        revision: binding.revision,
                        digest: binding.digest
                    )
                ),
                digest: artifact.digest
            )
        }
        let subject = Lint.Check.Subject(
            identity: configuration.subject.identity,
            root: configuration.subject.root,
            artifacts: orphaned
        )
        let evidence = configuration.evidence.map { evidence -> Lint.Check.Artifact.Evidence in
            .init(
                subject: evidence.subject,
                artifact: orphaned.first { $0.path == evidence.artifact.path } ?? evidence.artifact,
                predicate: evidence.predicate,
                actual: evidence.actual,
                expected: evidence.expected,
                verdict: evidence.verdict
            )
        }

        let report = configurationReport(
            configuration: (subject, evidence),
            measured: [measuredSourceSubject(identity: "rule-codes/example@revision")]
        )

        #expect(throws: Lint.Check.Report.Complete.Error.self) {
            try Lint.Check.Report.Complete(report, expected: report.commitment)
        }
        #expect(Lint.Check.Report.Status(report, expected: report.commitment) == .unmeasured)
    }
#endif
