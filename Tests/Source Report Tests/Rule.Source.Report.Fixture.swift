#if Command
    import Git
    import Source_Measurement
    import Source_Profile
    import Source_Report
    import Version

    extension Rule.Source.Report {
        struct Fixture: Sendable {
            var scope = Scope.workspace
            var references: [Rule::Rule.Source.Reason] = []
            var subjects = [Self.shop]
            var engines = [
                Commitment.Engine(id: Self.lint, artifactKinds: [.swift]),
                Commitment.Engine(id: Self.policy, artifactKinds: [.configuration]),
            ]
            var rules = [
                Commitment.Check(id: Self.length, controls: ["long line", "short line"]),
                Commitment.Check(id: Self.order, controls: ["unordered"]),
                Commitment.Check(id: Self.settings, controls: []),
            ]
            var requirements = [
                Commitment.Requirement(
                    subject: "shop",
                    engine: Self.lint,
                    artifacts: ["Sources/A.swift", "Sources/B.swift"],
                    rules: [Self.length, Self.order]
                )
            ]
            var predicates = [Commitment.Predicate(id: Self.settings, artifactKinds: [.configuration])]
            var predicateRequirements = [
                Commitment.Predicate.Requirement(subject: "shop", artifacts: ["lint.yml"], predicates: [Self.settings])
            ]
            var measurements = [Self.measurement()]
            var artifacts = [Self.evidence(.clean)]
            var controls = Self.controls
            var expected: Commitment?
            var reported: [Rule::Rule.Source.Subject]?
        }
    }

    extension Rule.Source.Report.Fixture {
        static let lint = Rule::Rule.Source.Engine.ID("lint")
        static let policy = Rule::Rule.Source.Engine.ID("policy")
        static let length = Rule::Rule.Source.Check.ID(engine: lint, token: "length")
        static let order = Rule::Rule.Source.Check.ID(engine: lint, token: "order")
        static let settings = Rule::Rule.Source.Check.ID(engine: policy, token: "settings")
        static let reason = Rule::Rule.Source.Reason(code: "code", detail: "detail")
        static let a = "/shop/Sources/A.swift"
        static let b = "/shop/Sources/B.swift"

        static func artifact(
            _ path: Git.Path,
            kind: Rule::Rule.Source.Artifact.Kind = .swift,
            purpose: Rule::Rule.Source.Artifact.Purpose = .governedSource,
            provenance: Rule::Rule.Source.Artifact.Provenance = .authored,
            digest: Swift.String = "00"
        ) -> Rule::Rule.Source.Artifact {
            .init(path: path, kind: kind, purpose: purpose, provenance: provenance, digest: .init(digest))
        }

        static func generated(
            owner: Swift.String = "shop",
            input: Swift.String = "policy",
            revision: Swift.String = "1",
            digest: Swift.String = "11"
        ) -> Rule::Rule.Source.Artifact {
            artifact(
                "lint.yml",
                kind: .configuration,
                purpose: .generatedPolicy,
                provenance: .generated(.init(owner: .init(owner), input: input, revision: .init(revision), digest: .init(digest)))
            )
        }

        static func control(
            _ identity: Swift.String,
            _ rule: Rule::Rule.Source.Check.ID = Self.length,
            _ expectation: Rule::Rule.Source.Artifact.Purpose.Control.Expectation = .findings(2),
            at path: Git.Path = "Tests/Long.swift"
        ) -> Rule::Rule.Source.Artifact {
            artifact(path, purpose: .control(.init(identity: identity, predicate: rule, expectation: expectation)))
        }

        static let sources = [artifact("Sources/A.swift"), artifact("Sources/B.swift")]
        static let shop = subject(sources + [control("long line"), generated()])

        static func subject(
            _ artifacts: [Rule::Rule.Source.Artifact],
            identity: Swift.String = "shop",
            root: Swift.String = "/shop"
        ) -> Rule::Rule.Source.Subject {
            .init(identity: identity, root: root, artifacts: artifacts)
        }

        static func proof(
            _ identity: Swift.String,
            _ rule: Rule::Rule.Source.Check.ID,
            _ expectation: Rule::Rule.Source.Artifact.Purpose.Control.Expectation,
            actual: Swift.Int,
            _ verdict: Rule::Rule.Source.Artifact.Verdict = .clean
        ) -> Rule::Rule.Source.Check.Control.Evidence {
            .init(identity: identity, rule: rule, expectation: expectation, actualFindings: actual, verdict: verdict)
        }

        static let controls = [
            proof("long line", length, .findings(2), actual: 2),
            proof("short line", length, .clean, actual: 0),
            proof("unordered", order, .findings(1), actual: 1),
        ]

        static func observation(
            _ file: Swift.String,
            _ rule: Rule::Rule.Source.Check.ID,
            applicable: Swift.Bool = true,
            coverage: Rule::Rule.Source.Check.Coverage = .measured
        ) -> Rule::Rule.Source.Check.Observation {
            .init(file: file, rule: rule, applicable: applicable, coverage: coverage)
        }

        static let observations = [
            observation(a, length), observation(a, order), observation(b, length), observation(b, order, applicable: false),
        ]

        static func finding(
            _ file: Swift.String? = Self.a,
            _ rule: Rule::Rule.Source.Check.ID = Self.length,
            line: Swift.UInt = 3,
            message: Swift.String = "too long",
            isWarning: Swift.Bool = false
        ) -> Rule::Rule.Source.Finding {
            .init(
                rule: rule,
                diagnostic: .init(
                    location: .init(fileID: file ?? "nowhere", filePath: file.map { "\($0)" }, line: .init(line), column: 1),
                    severity: isWarning ? .warning : .error,
                    identifier: rule.token,
                    message: message
                ),
                repair: .automatic
            )
        }

        static func repair(
            _ file: Swift.String = Self.a,
            _ rule: Rule::Rule.Source.Check.ID = Self.length
        ) -> Rule::Rule.Source.Repair.Evidence {
            .init(file: file, rule: rule, disposition: .refused(reason))
        }

        static func evidence(
            _ verdict: Rule::Rule.Source.Artifact.Verdict,
            actual: Swift.String = "22",
            artifact: Rule::Rule.Source.Artifact = Self.generated(),
            predicate: Rule::Rule.Source.Check.ID = Self.settings,
            subject: Swift.String = "shop"
        ) -> Rule::Rule.Source.Artifact.Evidence {
            .init(
                subject: subject,
                artifact: artifact,
                predicate: predicate,
                actual: .init(digest: .init(actual), schema: .init("s")),
                expected: .init(digest: .init("22"), schema: .init("s")),
                verdict: verdict
            )
        }

        static func measurement(
            engine: Rule::Rule.Source.Engine.ID = Self.lint,
            subject: Rule::Rule.Source.Subject = Self.shop,
            active: [Rule::Rule.Source.Check.ID] = [Self.length, Self.order],
            applicable: [Rule::Rule.Source.Check.ID] = [Self.length, Self.order],
            files: [Swift.String] = [Self.a, Self.b],
            observations: [Rule::Rule.Source.Check.Observation] = Self.observations,
            suppressions: [Rule::Rule.Source.Finding] = [],
            repairs: [Rule::Rule.Source.Repair.Evidence] = [],
            controls: [Rule::Rule.Source.Check.Control.Evidence] = Self.controls,
            verdict: Rule::Rule.Source.Measurement.Verdict = .clean
        ) -> Rule::Rule.Source.Measurement {
            .init(
                engine: engine,
                subject: subject,
                rules: .init(active: active, applicable: applicable),
                files: files,
                observations: observations,
                suppressions: suppressions,
                repairs: repairs,
                controls: controls,
                verdict: verdict
            )
        }

        var commitment: Rule::Rule.Source.Report.Commitment {
            .init(
                subjects: subjects,
                engines: engines,
                rules: rules,
                requirements: requirements,
                predicates: predicates,
                predicateRequirements: predicateRequirements
            )
        }

        var report: Rule::Rule.Source.Report {
            .init(
                scope: scope,
                profile: .init("33"),
                commitment: commitment,
                subjects: reported ?? subjects,
                references: references,
                measurements: measurements,
                artifacts: artifacts,
                controls: controls
            )
        }

        var fault: Rule::Rule.Source.Report.Complete.Error? {
            do throws(Rule::Rule.Source.Report.Complete.Error) {
                _ = try Rule::Rule.Source.Report.Complete(report, expected: expected ?? commitment)
                return nil
            } catch {
                return error
            }
        }
    }
#endif
