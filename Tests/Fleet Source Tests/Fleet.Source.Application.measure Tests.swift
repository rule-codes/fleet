#if Command
    import File_System
    import Fleet
    import Fleet_Source_Policy
    import Fleet_Source_Profile
    import Git
    import Source_Execution
    import Source_Measurement
    import Source_Profile
    import Source_Repair
    import Source_Report
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Source

    @Suite(.tested, .hang)
    struct `Fleet.Source.Application.measure Tests` {
        typealias Application = Fleet.Source.Application

        static let engines = ["swift-format", "swift-linter", "swiftlint"]

        static func isClean(_ evidence: Fleet.Source.Artifact.Evidence) -> Swift.Bool {
            if case .clean = evidence.verdict { true } else { false }
        }

        static func reasons(_ report: Fleet::Fleet.Source.Report) -> Swift.Set<Swift.String> {
            Swift.Set(
                report.measurements.flatMap { measurement -> [Swift.String] in
                    if case .unmeasured(let reasons) = measurement.verdict { reasons.map(\.code) } else { [] }
                }
            )
        }

        static func findings(_ report: Fleet::Fleet.Source.Report, of engine: Swift.String) -> [Fleet.Source.Finding] {
            report.measurements.filter { $0.engine.token == engine }.flatMap { measurement -> [Fleet.Source.Finding] in
                if case .findings(let findings) = measurement.verdict { findings } else { [] }
            }
        }

        @Test
        func `each engine measures the package, and the report commits to what each must cover`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let subject = try prepared.subject()
            let report = try await Application(process: prepared.tools.process).measure(subject: subject, bundle: .rule, jobs: 2, preparation: preparation)

            #expect(report.scope == .workspace)
            #expect(report.references.isEmpty && Self.reasons(report).isEmpty)
            #expect(report.measurements.map(\.engine.token) == Self.engines)
            #expect(report.subjects.map(\.identity) == ["control:source-profile", subject.identity])
            #expect(report.commitment.requirements.map(\.engine.token).sorted() == Self.engines)
            #expect(report.commitment.requirements.allSatisfy { $0.artifacts == ["Package.swift", "Sources/A/A.swift"] })
            #expect(report.artifacts.allSatisfy(Self.isClean) && report.artifacts.count == 4)
            #expect(!report.controls.isEmpty)
            #expect(Swift.Set(report.controls.map(\.identity)).count == report.controls.count)
            #expect(Fleet::Fleet.Source.Report.Status(report, expected: report.commitment) != .unmeasured)
            let policies = report.commitment.engines.map { ($0.id.token, $0.controlPolicy) }
            #expect(policies.filter { $0.1 == .transitionalExternal }.map(\.0).sorted() == ["swift-format", "swiftlint"])
        }

        @Test
        func `with engines named, only those are asked and committed to`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let report = try await Application(process: prepared.tools.process)
                .measure(subject: prepared.subject(), bundle: .rule, engines: [.init("swiftlint")], preparation: preparation)
            #expect(report.scope == .partial)
            #expect(report.measurements.map(\.engine.token) == ["swiftlint"])
            #expect(report.commitment.requirements.map(\.engine.token) == ["swiftlint"])
        }

        @Test
        func `with files named, swift-linter reads those and the manifest, and the others read all`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum A {}\n", "Sources/A/B.swift": "enum B {}\n"])
            let preparation = try await prepared.prepare()
            let report = try await Application(process: prepared.tools.process)
                .measure(subject: prepared.subject(), bundle: .rule, only: ["Sources/A/A.swift"], preparation: preparation)
            let artifacts = Swift.Dictionary(uniqueKeysWithValues: report.commitment.requirements.map { ($0.engine.token, $0.artifacts) })
            #expect(artifacts["swift-linter"] == ["Package.swift", "Sources/A/A.swift"])
            #expect(artifacts["swiftlint"] == ["Package.swift", "Sources/A/A.swift", "Sources/A/B.swift"])
            let linted = report.measurements.first { $0.engine.token == "swift-linter" }
            #expect(linted?.files == ["Package.swift", "Sources/A/A.swift"].map { "\(prepared.root)/\($0)" })
        }

        @Test
        func `a finding on a rule for sources is a warning in Tests, and a refined conformance is none`() async throws {
            let prepared = try Prepared([
                "Sources/A/A.swift": "enum A {}\n", "Tests/A Tests/A Tests.swift": "enum B {}\n",
                "Sources/A/R.swift": "protocol P: Q {}\nextension S: @retroactive Q, P {}\n",
            ])
            let preparation = try await prepared.prepare()
            prepared.tools.answers.withLock { [root = prepared.root] answers in
                let said =
                    ["Sources/A/A.swift", "Tests/A Tests/A Tests.swift"].map { "\(root)/\($0):1:1: error: [NeverForceUnwrap] do not\n" }.joined()
                    + "\(root)/Sources/A/R.swift:2:1: error: [AvoidRetroactiveConformances] do not\n"
                answers.format = { _ in said }
            }
            let report = try await Application(process: prepared.tools.process).measure(subject: prepared.subject(), bundle: .rule, preparation: preparation)
            let found = Self.findings(report, of: "swift-format")
            #expect(found.map(\.diagnostic.identifier) == ["NeverForceUnwrap", "NeverForceUnwrap"])
            #expect(found.map(\.diagnostic.severity) == [.error, .warning])
        }

        @Test
        func `a preparation for another package, or one that is stale, measures nothing`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let application = Application(process: prepared.tools.process)
            let subject = try prepared.subject()
            let other = Fleet.Source.Subject(identity: "rule-codes/other", root: subject.root, artifacts: subject.artifacts)
            let foreign = try await application.measure(subject: other, bundle: .rule, preparation: preparation)
            #expect(foreign.references == [.init(code: "stale-subject", detail: "rule-codes/other")])
            #expect(foreign.scope == .workspace && foreign.measurements.isEmpty && foreign.subjects.isEmpty)
            try prepared.folder.write("changed", to: "package/.source/.swiftlint.yml")
            let stale = try await application.measure(subject: subject, bundle: .rule, engines: [], preparation: preparation)
            #expect(stale.references.map(\.code) == ["stale-configuration"] && stale.scope == .partial)
        }

        static func changed(
            _ preparation: Fleet.Source.Preparation,
            revision: Swift.String? = nil,
            linter: Swift.String? = nil,
            profiles: [Swift.String: Fleet.Source.Profile.Digest]? = nil,
            verified: [Swift.String]? = nil
        ) -> Fleet.Source.Preparation {
            .init(
                policyRevision: revision.map { .init($0) } ?? preparation.policyRevision,
                binding: preparation.binding,
                format: preparation.format,
                lint: preparation.lint,
                linter: .init(executable: linter ?? preparation.linter.executable, tool: preparation.linter.tool),
                directory: preparation.directory,
                profiles: profiles ?? preparation.profiles,
                verifiedProfiles: verified ?? preparation.verifiedProfiles
            )
        }

        @Test
        func `a profile that was not shown, was changed or belongs to other tools leaves every engine unmeasured`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            func reasons(_ preparation: Fleet.Source.Preparation) async throws -> Swift.Set<Swift.String> {
                let report = try await Application(process: prepared.tools.process).measure(subject: prepared.subject(), bundle: .rule, preparation: preparation)
                #expect(report.measurements.map(\.engine.token) == Self.engines)
                return Self.reasons(report)
            }
            #expect(try await reasons(Self.changed(preparation, verified: ["product"])) == ["unverified-profile"])
            #expect(try await reasons(Self.changed(preparation, profiles: ["rule": .init("another")])) == ["stale-profile"])
            try prepared.folder.write("{}", to: "package/.source/rule-source-linter-profile.json")
            #expect(try await reasons(preparation) == ["stale-configuration"])
        }

        @Test
        func `a package that changes while it is measured is not measured`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let subject = try prepared.subject()
            let file = "\(prepared.root)/Sources/A/A.swift"
            prepared.tools.answers.withLock { answers in
                answers.format = { _ in
                    Fixture.createFile(file, contents: Swift.Array("enum C {}\n".utf8))
                    return ""
                }
            }
            let application = Application(process: prepared.tools.process)
            let changed = try await application.measure(subject: subject, bundle: .rule, preparation: preparation)
            #expect(Self.reasons(changed) == ["source-changed"])
            let git = "\(prepared.root)/.git"
            prepared.tools.answers.withLock { answers in
                answers.format = { _ in
                    Fixture.discard(git)
                    Fixture.discard(file)
                    return "\(file):1:1: error: [AvoidRetroactiveConformances] do not\n"
                }
            }
            let gone = try await application.measure(subject: subject, bundle: .rule, preparation: preparation)
            #expect(Self.reasons(gone) == ["source-changed"])
        }

        @Test
        func `a preparation is stale by its policy, by a tool and by a configuration`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            #expect(Application.staleness(of: Self.changed(preparation, revision: "older")) == .init(code: "stale-profile", detail: "older"))
            #expect(Application.staleness(of: Self.changed(preparation, linter: "")) == .init(code: "stale-tool", detail: "\(prepared.root)/.source"))
            let format = prepared.folder.text("package/.source/.swift-format") ?? ""
            try prepared.folder.write("{}", to: "package/.source/.swift-format")
            #expect(Application.staleness(of: preparation) == .init(code: "stale-configuration", detail: ".swift-format"))
            try prepared.folder.write(format, to: "package/.source/.swift-format")
            #expect(Application.staleness(of: preparation) == nil)
            try prepared.folder.write("{}", to: "package/.source/.swiftlint.yml")
            #expect(Application.staleness(of: preparation)?.code == "stale-configuration")
        }

        @Test
        func `each configuration is judged by its content and its schema`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            func verdict(_ text: Swift.String?, at name: Swift.String) throws -> (code: Swift.String, schema: Swift.String) {
                let file = "package/.source/\(name)"
                let kept = prepared.folder.text(file) ?? ""
                if let text { try prepared.folder.write(text, to: file) } else { try Fixture.remove("\(prepared.folder.path)/\(file)") }
                let all = try Application.configuration(policy: .current, preparation: preparation).evidence
                try prepared.folder.write(kept, to: file)
                #expect(all.count(where: Self.isClean) == 3)
                let evidence = try #require(all.first { $0.artifact.path.description == name })
                let schema = "\(evidence.actual.schema.token)"
                switch evidence.verdict {
                case .clean: return ("clean", schema)
                case .findings(let reasons), .unmeasured(let reasons): return (reasons.map(\.code).joined(), schema)
                }
            }
            let format = ".swift-format"
            let linter = "rule-source-linter-profile.json"
            #expect(try verdict(nil, at: format) == ("configuration-read", "unreadable"))
            #expect(try verdict("{\"version\": 1}", at: format) == ("configuration-identity", "swift-format:1"))
            #expect(try verdict("{\"version\": 7}", at: format) == ("configuration-identity", "swift-format:7"))
            #expect(try verdict("{\"schema\": 1}", at: format) == ("configuration-schema", "malformed"))
            #expect(try verdict("no JSON", at: format) == ("configuration-schema", "malformed"))
            #expect(try verdict("{\"version\": \"1\"}", at: format) == ("configuration-schema", "malformed"))
            #expect(try verdict("[]", at: linter) == ("configuration-schema", "malformed"))
            #expect(try verdict("{\"schema\": 2}", at: linter) == ("configuration-identity", "swift-linter-profile:2"))
            #expect(try verdict("rules", at: ".swiftlint.yml").code == "configuration-identity")
        }

        @Test
        func `a file that cannot be read is not generated`() throws {
            let subject = Fleet.Source.Subject(
                identity: "rule-codes/example",
                root: "/no/such/folder",
                artifacts: [.init(path: "A.swift", kind: .swift, purpose: .governedSource, provenance: .authored, digest: .init("00"))]
            )
            #expect(Application.generated(in: subject).isEmpty)
        }

        @Test
        func `a bundle is found by its name`() async throws {
            #expect(try Application.bundle("product") == .product)
            #expect(await Folder.message { () throws(Fleet.Error) in _ = try Application.bundle("none") } == "invalid source bundle none")
        }

        @Test
        func `the measurer names every tool and rule that decides a finding`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let rule = Application.measurer(of: preparation, bundle: .rule)
            #expect(rule.count == 64)
            #expect(rule == Application.measurer(of: Self.changed(preparation, linter: "/elsewhere"), bundle: .rule))
            #expect(rule != Application.measurer(of: preparation, bundle: .product))
            #expect(rule != Application.measurer(of: Self.changed(preparation, revision: "older"), bundle: .rule))
        }

        @Test
        func `an engine registered twice, one the profile lacks and one that answers twice are refused`() async throws {
            let application = Application(process: Tools().process)
            let measurement = Fleet.Source.Measurement(
                engine: .init("one"),
                subject: .init(identity: "", root: "", artifacts: []),
                rules: .init(active: [], applicable: []),
                files: [],
                verdict: .clean
            )
            #expect(
                await Folder.message { () throws(Fleet.Error) in
                    _ = try Application.execution { () throws(Fleet.Source.Execution.Error) in try .init(drivers: [application.linter, application.linter]) }
                }
                .hasPrefix("cannot register source engines: ")
            )
            #expect(
                await Folder.message { () throws(Fleet.Error) in _ = try Application.engine(.init("one"), of: .init(revision: "r", engines: [])) }
                    == "the source profile has no one engine"
            )
            #expect(try Application.only([measurement], of: .init("one")).engine.token == "one")
            #expect(
                await Folder.message { () throws(Fleet.Error) in _ = try Application.only([measurement, measurement], of: .init("one")) }
                    == "one returned 2 measurements, expected one"
            )
        }
    }
#endif
