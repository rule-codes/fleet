#if Command
    import Git
    import Fleet
    import Source_Measurement
    import Source_Profile
    import Testing

    @testable import Source_Repair

    extension Fleet.Source.Repair.Staging {
        @Suite struct Test {
            typealias Measurement = Fleet.Source.Measurement
            typealias Evidence = Fleet.Source.Repair.Evidence

            static func finding(
                _ file: Swift.String,
                repair: Fleet.Source.Repair.Capability = .automatic,
                rule: Fleet.Source.Check.ID = Fixture.rule
            ) -> Fleet.Source.Finding {
                .init(
                    rule: rule,
                    diagnostic: .init(
                        location: .init(fileID: file, filePath: "\(file)", line: 1, column: 1),
                        severity: .error,
                        identifier: rule.token,
                        message: "wrong"
                    ),
                    repair: repair
                )
            }

            static func rewrite(
                _ path: Swift.String = "/repo/A.swift",
                as contents: Swift.String = "new",
                file: Swift.String = "/repo/A.swift",
                rule: Fleet.Source.Check.ID = Fixture.rule
            ) -> Evidence {
                .init(file: file, rule: rule, disposition: .edits([.rewrite(path: path, contents: contents)]))
            }

            static func measurement(
                _ verdict: Measurement.Verdict = .findings([finding("/repo/A.swift")]),
                engine: Fleet.Source.Engine.ID = Fixture.engine,
                subject: Fleet.Source.Subject = Fixture.subject,
                rules: Measurement.Rules = .init(active: [Fixture.rule], applicable: [Fixture.rule]),
                files: [Swift.String] = ["/repo/A.swift", "/repo/B.swift"],
                observations: [Fleet.Source.Check.Observation] = [
                    .init(file: "/repo/A.swift", rule: Fixture.rule, applicable: true, coverage: .measured)
                ],
                suppressions: [Fleet.Source.Finding] = [],
                repairs: [Evidence] = []
            ) -> Measurement {
                .init(
                    engine: engine,
                    subject: subject,
                    rules: rules,
                    files: files,
                    observations: observations,
                    suppressions: suppressions,
                    repairs: repairs,
                    verdict: verdict
                )
            }

            static func staging(
                _ measurements: [Measurement] = [measurement(repairs: [rewrite()])],
                subject: Fleet.Source.Subject = Fixture.subject,
                sources: Fleet.Source.Files.Digest = Fixture.sources,
                memory: Fixture.Memory = .init()
            ) throws(Fleet.Source.Reason) -> Fleet.Source.Repair.Staging {
                try .init(subject: subject, profile: Fixture.profile, sources: sources, measurements: measurements, fileSystem: memory.disk)
            }

            static func refusals(_ measurements: [Measurement]) throws -> [Fleet.Source.Reason] {
                try staging(measurements).refusals.map(\.reason)
            }

            static func failure(_ body: () throws(Fleet.Source.Reason) -> Fleet.Source.Repair.Staging) -> Fleet.Source.Reason? {
                do throws(Fleet.Source.Reason) { _ = try body() } catch { return error }
                return nil
            }

            @Test func `a rewrite of a finding becomes one operation and one promise per file`() throws {
                let staging = try Self.staging()
                #expect(staging.refusals.isEmpty)
                #expect(staging.files.map(\.contents) == [Fixture.bytes("new"), Fixture.bytes("b")])
                let plan = staging.finish(remeasured: [Self.measurement(.clean)])
                #expect(plan.refusals.isEmpty)
                let binding = try Fixture.subject.binding
                #expect(plan.subject == binding)
                #expect(plan.profile == Fixture.profile)
                #expect(plan.sources == Fixture.sources)
                #expect(
                    plan.operations == [.rewrite(path: "A.swift", expected: Fixture.digest("a"), replacement: Fixture.bytes("new"))]
                )
                #expect(
                    plan.postconditions == [
                        .file(path: "A.swift", digest: Fixture.digest("new")), .file(path: "B.swift", digest: Fixture.digest("b")),
                    ]
                )
            }

            @Test func `a finding without a path is matched by the name of its file`() throws {
                let finding = Fleet.Source.Finding(
                    rule: Fixture.rule,
                    diagnostic: .init(
                        location: .init(fileID: "/repo/A.swift", filePath: nil, line: 1, column: 1),
                        severity: .error,
                        identifier: "format",
                        message: "wrong"
                    ),
                    repair: .automatic
                )
                #expect(try Self.refusals([Self.measurement(.findings([finding]), repairs: [Self.rewrite()])]).isEmpty)
            }

            @Test func `a path may be written from the root of the package or from the root of the disk`() throws {
                for (path, root) in [("A.swift", "/repo"), ("/repo/A.swift", "/repo/")] {
                    let subject = Fleet.Source.Subject(identity: "x", root: root, artifacts: Fixture.subject.artifacts)
                    let staging = try Self.staging([Self.measurement(subject: subject, repairs: [Self.rewrite(path)])], subject: subject)
                    #expect(staging.operations.flatMap(\.edit.paths) == ["A.swift"])
                }
            }

            @Test func `files that are not those that were measured stop the repair`() {
                let twice = Fleet.Source.Subject(
                    identity: "x",
                    root: "/repo",
                    artifacts: [Fixture.artifact("A.swift"), Fixture.artifact("A.swift")]
                )
                #expect(Self.failure { () throws(Fleet.Source.Reason) in try Self.staging(subject: twice) } == .init(code: "path-collision", detail: "A.swift"))
                #expect(
                    Self.failure { () throws(Fleet.Source.Reason) in try Self.staging(memory: .init([:])) } == .init(code: "missing", detail: "A.swift")
                )
                #expect(
                    Self.failure { () throws(Fleet.Source.Reason) in try Self.staging(sources: .init("old")) } == .init(code: "stale-sources", detail: "old")
                )
            }

            @Test func `measurements that do not fit the subject stop the repair`() {
                let other = Fleet.Source.Subject(identity: "other", root: "/repo", artifacts: [])
                #expect(
                    Self.failure { () throws(Fleet.Source.Reason) in try Self.staging([Self.measurement(.clean), Self.measurement(.clean)]) }
                        == .init(code: "duplicate-engine", detail: "rule-codes/example")
                )
                #expect(
                    Self.failure { () throws(Fleet.Source.Reason) in try Self.staging([Self.measurement(subject: other)]) }
                        == .init(code: "stale-subject", detail: "other")
                )
            }

            @Test(arguments: [("/repo/No.swift", "malformed-rewrite", "No.swift"), ("/etc/A.swift", "path-escape", "/etc/A.swift"), ("../A.swift", "path-escape", "../A.swift")])
            func `a rewrite of a file outside the measured ones stops the repair`(_ path: Swift.String, _ code: Swift.String, _ detail: Swift.String) {
                #expect(
                    Self.failure { () throws(Fleet.Source.Reason) in try Self.staging([Self.measurement(repairs: [Self.rewrite(path)])]) }
                        == .init(code: code, detail: detail)
                )
            }

            @Test func `two tools that rewrite one file stop the repair`() {
                let engine = Fleet.Source.Engine.ID("swiftlint")
                let rule = Fleet.Source.Check.ID(engine: engine, token: "comma")
                #expect(
                    Self.failure { () throws(Fleet.Source.Reason) in
                        try Self.staging([
                            Self.measurement(repairs: [Self.rewrite()]),
                            Self.measurement(.findings([Self.finding("/repo/A.swift", rule: rule)]), engine: engine, repairs: [Self.rewrite(rule: rule)]),
                        ])
                    } == .init(code: "overlapping-engine-conflict", detail: "A.swift")
                )
            }

            @Test func `what one measurement cannot vouch for is refused, not repaired`() throws {
                let reason = Fleet.Source.Reason(code: "why", detail: "so")
                #expect(try Self.refusals([Self.measurement(.unmeasured([reason]))]) == [reason])
                #expect(try Self.refusals([Self.measurement(.notRequested)]) == [.init(code: "not-requested", detail: "swift-format")])
                #expect(try Self.refusals([Self.measurement(.clean, repairs: [Self.rewrite()])]).isEmpty)
                #expect(try Self.refusals([Self.measurement(.findings([Self.finding("/repo/A.swift", repair: .unavailable(reason))]), repairs: [Self.rewrite()])]).isEmpty)
                let missing = Fleet.Source.Reason(code: "repair-selection", detail: "automatic evidence is missing for format at /repo/A.swift")
                #expect(try Self.refusals([Self.measurement()]) == [missing])
                #expect(
                    try Self.refusals([Self.measurement(.findings([Self.finding("/repo/B.swift"), Self.finding("/repo/A.swift")]))]) == [
                        missing, .init(code: "repair-selection", detail: "automatic evidence is missing for format at /repo/B.swift"),
                    ]
                )
                #expect(
                    try Self.refusals([Self.measurement(suppressions: [Self.finding("/repo/A.swift")], repairs: [Self.rewrite()])])
                        == [.init(code: "suppression", detail: "swift-format")]
                )
                #expect(try Self.refusals([Self.measurement(suppressions: [Self.finding("/repo/B.swift")], repairs: [Self.rewrite()])]).isEmpty)
            }

            @Test func `a clean tool that repairs what another tool found is refused`() throws {
                let clean = Fleet.Source.Engine.ID("swiftlint")
                let found = Self.measurement(repairs: [Self.rewrite()])
                let other = Self.measurement(.clean, engine: clean, repairs: [Self.rewrite()])
                #expect(try Self.refusals([found, other]) == [.init(code: "non-idempotent", detail: "swiftlint")])
            }

            @Test(arguments: [
                (Evidence.Disposition.unchanged, "automatic evidence was unchanged"),
                (.refused(.init(code: "", detail: "")), "automatic evidence was refused"),
                (.edits([]), "automatic evidence was not one rewrite"),
                (.edits([.delete(path: "/repo/A.swift")]), "automatic evidence was not one rewrite"),
                (.edits([.rewrite(path: "/repo/A.swift", contents: ""), .delete(path: "/repo/B.swift")]), "automatic evidence was not one rewrite"),
            ])
            func `evidence that is not one rewrite is refused`(_ disposition: Evidence.Disposition, _ detail: Swift.String) throws {
                let evidence = Evidence(file: "/repo/A.swift", rule: Fixture.rule, disposition: disposition)
                #expect(try Self.refusals([Self.measurement(repairs: [evidence])]) == [.init(code: "repair-selection", detail: detail)])
            }

            @Test func `a second measurement must find the repair complete`() throws {
                let staging = try Self.staging()
                func refusals(_ measurements: [Measurement]) -> [Fleet.Source.Reason] {
                    staging.finish(remeasured: measurements).refusals.map(\.reason)
                }
                let reason = Fleet.Source.Reason(code: "why", detail: "so")
                let engines = Fleet.Source.Reason(code: "remeasurement-engines", detail: "rule-codes/example")
                let incomplete = Fleet.Source.Reason(code: "incomplete-remeasurement", detail: "swift-format")
                let other = Fleet.Source.Subject(identity: "other", root: "/repo", artifacts: [])
                let linter = Fleet.Source.Engine.ID("swiftlint")
                #expect(refusals([]) == [engines])
                #expect(refusals([Self.measurement(.clean), Self.measurement(.clean)]) == [engines])
                #expect(refusals([Self.measurement(.clean), Self.measurement(.clean, engine: linter, observations: [])]) == [engines])
                #expect(refusals([Self.measurement(.clean, subject: other)]) == [.init(code: "stale-subject", detail: "other")])
                #expect(refusals([Self.measurement(.clean, repairs: [Self.rewrite()])]) == [.init(code: "non-idempotent", detail: "swift-format")])
                let refused = Evidence(file: "/repo/A.swift", rule: Fixture.rule, disposition: .refused(reason))
                #expect(refusals([Self.measurement(.clean, repairs: [refused])]) == [.init(code: "non-idempotent", detail: "swift-format")])
                let unchanged = Evidence(file: "/repo/A.swift", rule: Fixture.rule, disposition: .unchanged)
                #expect(refusals([Self.measurement(.clean, repairs: [unchanged, Self.rewrite(file: "/repo/B.swift")])]).isEmpty)
                #expect(
                    refusals([Self.measurement(.clean, suppressions: [Self.finding("/repo/A.swift")])]) == [.init(code: "suppression", detail: "swift-format")]
                )
                #expect(refusals([Self.measurement(.clean, suppressions: [Self.finding("/repo/B.swift")])]).isEmpty)
                #expect(refusals([Self.measurement(.clean, files: ["/repo/B.swift"])]) == [incomplete])
                #expect(refusals([Self.measurement(.clean, rules: .init(active: [], applicable: [Fixture.rule]))]) == [incomplete])
                #expect(refusals([Self.measurement(.clean, rules: .init(active: [Fixture.rule], applicable: []))]) == [incomplete])
                for observation in [
                    Fleet.Source.Check.Observation(file: "/repo/B.swift", rule: Fixture.rule, applicable: true, coverage: .measured),
                    .init(file: "/repo/A.swift", rule: .init(engine: Fixture.engine, token: "other"), applicable: true, coverage: .measured),
                    .init(file: "/repo/A.swift", rule: Fixture.rule, applicable: false, coverage: .measured),
                    .init(file: "/repo/A.swift", rule: Fixture.rule, applicable: true, coverage: .unmeasured(reason)),
                ] {
                    #expect(refusals([Self.measurement(.clean, observations: [observation])]) == [incomplete])
                }
                #expect(refusals([Self.measurement()]) == [.init(code: "postmeasurement-findings", detail: "swift-format")])
                #expect(refusals([Self.measurement(.findings([Self.finding("/repo/B.swift")]))]).isEmpty)
                #expect(refusals([Self.measurement(.findings([Self.finding("/repo/A.swift", repair: .unavailable(reason))]))]).isEmpty)
                #expect(refusals([Self.measurement(.unmeasured([reason]))]) == [reason])
                #expect(refusals([Self.measurement(.notRequested)]) == [.init(code: "not-requested", detail: "swift-format")])
            }
        }
    }
#endif
