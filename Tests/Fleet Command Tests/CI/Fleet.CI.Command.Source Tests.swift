#if Command
    import Command
    import File_System
    import Git
    import Fleet
    import Fleet_Source_Policy
    import Source_Report
    import Testing

    import struct Swift.String

    @testable import Fleet_Command

    @Test
    func `CI source parses one exact package subject`() throws {
        let command = try Command.parse(
            Fleet.CI.Command.Source.self,
            from: [
                "--repository", "rule-codes/iso-639",
                "--revision", String(repeating: "a", count: 40),
                "--root", "/work/iso-639",
                "--jobs", "3",
            ],
            initial: .init()
        )

        #expect(command.repository == "rule-codes/iso-639")
        #expect(command.revision == String(repeating: "a", count: 40))
        #expect(command.root == "/work/iso-639")
        #expect(command.xcodeApplication.isEmpty)
        #expect(command.jobs == 3)
    }

    @Test
    func `CI source takes an Xcode application on macOS only, and needs none anywhere`() {
        typealias Source = Fleet.CI.Command.Source
        #expect(Source.refusal(xcodeApplication: "", on: .macOSARM64) == nil)
        #expect(Source.refusal(xcodeApplication: "", on: .linuxX86_64) == nil)
        #expect(Source.refusal(xcodeApplication: "", on: nil) == nil)
        #expect(Source.refusal(xcodeApplication: "/Applications/Xcode_27.2.app", on: .macOSARM64) == nil)
        #expect(
            Source.refusal(xcodeApplication: "/Applications/Xcode_27.2.app", on: .linuxX86_64)
                == "--xcode-application is accepted on macOS only"
        )
        #expect(
            Source.refusal(xcodeApplication: "/Applications/Xcode_27.2.app", on: nil)
                == "--xcode-application is accepted on macOS only"
        )
        #expect(
            Source.refusal(xcodeApplication: "/tmp/Xcode.app", on: .macOSARM64)
                == "--xcode-application must name an application under /Applications"
        )
        #expect(
            Source.refusal(xcodeApplication: "/Applications/Xcode", on: .macOSARM64)
                == "--xcode-application must name an application under /Applications"
        )
    }

    @Test(arguments: [
        [
            "--repository", "rule-codes/iso-639",
            "--revision", "not-a-commit",
            "--root", "/work/iso-639",
        ],
        [
            "--repository", "rule-codes/iso-639",
            "--revision", String(repeating: "a", count: 40),
            "--root", "/work/iso-639",
            "--xcode-application", "/tmp/Xcode.app",
        ],
        [
            "--repository", "rule-codes/iso-639",
            "--revision", String(repeating: "a", count: 40),
            "--root", "/work/iso-639",
            "--bundle", "rule",
        ],
        [
            "--repository", "rule-codes/iso-639",
            "--revision", String(repeating: "a", count: 40),
            "--root", "relative/swift-iso-639",
        ],
    ])
    func `CI source refuses inexact policy inputs`(_ arguments: [String]) {
        #expect(throws: Command.Error.self) {
            _ = try Command.parse(
                Fleet.CI.Command.Source.self,
                from: arguments,
                initial: .init()
            )
        }
    }

    @Test
    func `CI source exit policy defaults to strict as CI runs it and parses advisory`() throws {
        let base = [
            "--repository", "rule-codes/iso-639",
            "--revision", String(repeating: "a", count: 40),
            "--root", "/work/iso-639",
        ]
        let strict = try Command.parse(Fleet.CI.Command.Source.self, from: base, initial: .init())
        let advisory = try Command.parse(
            Fleet.CI.Command.Source.self,
            from: base + ["--exit-policy", "advisory"],
            initial: .init()
        )

        #expect(advisory.exitPolicy == "advisory")
        #expect(strict.exitPolicy == "strict")
        #expect(throws: Command.Error.self) {
            _ = try Command.parse(
                Fleet.CI.Command.Source.self,
                from: base + ["--exit-policy", "lenient"],
                initial: .init()
            )
        }
    }

    @Test
    func `CI source exit policy fails only strict runs with error findings`() {
        let advisory = Fleet.CI.Command.Source.Policy.advisory
        let strict = Fleet.CI.Command.Source.Policy.strict

        #expect(advisory.code(status: .clean, errors: false) == 0)
        #expect(advisory.code(status: .findings, errors: true) == 0)
        #expect(advisory.code(status: .unmeasured, errors: false) == 2)
        #expect(strict.code(status: .clean, errors: false) == 0)
        #expect(strict.code(status: .findings, errors: false) == 0)
        #expect(strict.code(status: .findings, errors: true) == 1)
        #expect(strict.code(status: .unmeasured, errors: true) == 2)
    }

    enum `Policy Report` {
        static let digest = String(repeating: "0", count: 64)
        static let engine = Fleet.Source.Engine.ID("swift-format")
        static let rule = Fleet.Source.Check.ID(engine: engine, token: "AlwaysUseLowerCamelCase")
        static let predicate = Fleet.Source.Check.ID(engine: engine, token: "PolicyIdentity")
        static let root = "/work/iso-639"
        static let path: Git.Path = "Sources/ISO639.swift"
        static let file = root + "/" + path.description
        static let control = "fixture-control"
        static let reason = Fleet.Source.Reason(code: "fixture", detail: "fixture finding")
        static let artifact = Fleet.Source.Artifact(
            path: path,
            kind: .swift,
            purpose: .governedSource,
            provenance: .authored,
            digest: .init(digest)
        )
        static let subject = Fleet.Source.Subject(
            identity: "rule-codes/iso-639",
            root: root,
            artifacts: [artifact]
        )
        static let identity = Fleet.Source.Artifact.Identity(
            digest: .init(digest),
            schema: .init("swift-format")
        )
        static let commitment = Fleet.Source.Report.Commitment(
            subjects: [subject],
            engines: [.init(id: engine, artifactKinds: [.swift])],
            rules: [.init(id: rule, controls: [control]), .init(id: predicate, controls: [])],
            requirements: [.init(subject: subject.identity, engine: engine, artifacts: [path], rules: [rule])],
            predicates: [.init(id: predicate, artifactKinds: [.swift])],
            predicateRequirements: [.init(subject: subject.identity, artifacts: [path], predicates: [predicate])]
        )

        static func finding(_ severity: Diagnostic.Severity, line: Int = 1) -> Fleet.Source.Finding {
            .init(
                rule: rule,
                diagnostic: .init(
                    location: .init(fileID: "ISO639.swift", filePath: "\(file)", line: Text.Line.Number(UInt(line)), column: Text.Line.Column(_unchecked: Cardinal(UInt(1)))),
                    severity: severity,
                    identifier: rule.token,
                    message: "fixture finding"
                ),
                repair: .automatic
            )
        }

        static func report(
            findings: [Fleet.Source.Finding] = [],
            artifactFinding: Bool = false,
            controlFinding: Bool = false,
            transportsControl: Bool = true,
            unmeasured: [Fleet.Source.Reason]? = nil,
            unmeasuredObservation: Fleet.Source.Reason? = nil,
            unmeasuredEvidence: Fleet.Source.Reason? = nil
        ) -> Fleet.Source.Report {
            let controlEvidence = Fleet.Source.Check.Control.Evidence(
                identity: control,
                rule: rule,
                expectation: .clean,
                actualFindings: controlFinding ? 1 : 0,
                verdict: unmeasuredEvidence.map { .unmeasured([$0]) } ?? (controlFinding ? .findings([reason]) : .clean)
            )
            let controls = transportsControl ? [controlEvidence] : []
            return .init(
                scope: .workspace,
                profile: .init(digest),
                commitment: commitment,
                subjects: [subject],
                references: [],
                measurements: [
                    .init(
                        engine: engine,
                        subject: subject,
                        rules: .init(active: [rule], applicable: [rule]),
                        files: [file],
                        observations: [
                            .init(
                                file: file,
                                rule: rule,
                                applicable: true,
                                coverage: unmeasuredObservation.map { .unmeasured($0) } ?? .measured
                            )
                        ],
                        repairs: findings.isEmpty ? [] : [.init(file: file, rule: rule, disposition: .unchanged)],
                        controls: controls,
                        verdict: unmeasured.map { .unmeasured($0) }
                            ?? (findings.isEmpty ? .clean : .findings(findings))
                    )
                ],
                artifacts: [
                    .init(
                        subject: subject.identity,
                        artifact: artifact,
                        predicate: predicate,
                        actual: artifactFinding
                            ? .init(digest: .init(String(repeating: "1", count: 64)), schema: .init("swift-format"))
                            : identity,
                        expected: identity,
                        verdict: unmeasuredEvidence.map { .unmeasured([$0]) } ?? (artifactFinding ? .findings([reason]) : .clean)
                    )
                ],
                controls: controls
            )
        }
    }

    @Test
    func `CI source exit policy classifies complete real reports per evidence channel`() throws {
        typealias Policy = Fleet.CI.Command.Source.Policy
        let cases: [(report: Fleet.Source.Report, status: Fleet.Source.Report.Status, strict: Int32)] = [
            (`Policy Report`.report(), .clean, 0),
            (`Policy Report`.report(findings: [`Policy Report`.finding(.warning)]), .findings, 0),
            (`Policy Report`.report(findings: [`Policy Report`.finding(.error)]), .findings, 1),
            (`Policy Report`.report(artifactFinding: true), .findings, 1),
            (`Policy Report`.report(controlFinding: true), .findings, 1),
        ]

        for (report, expected, strict) in cases {
            _ = try Fleet.Source.Report.Complete(report, expected: report.commitment)
            let status = Fleet.Source.Report.Status(report, expected: report.commitment)
            let errors = report.errors

            #expect(status == expected)
            #expect(errors == (strict == 1))
            #expect(Policy.advisory.code(status: status, errors: errors) == 0)
            #expect(Policy.strict.code(status: status, errors: errors) == strict)
        }
    }

    @Test
    func `CI source exit policy keeps an incomplete real report at two under both policies`() {
        typealias Policy = Fleet.CI.Command.Source.Policy
        let report = `Policy Report`.report(findings: [`Policy Report`.finding(.error)], transportsControl: false)
        let status = Fleet.Source.Report.Status(report, expected: report.commitment)

        #expect(throws: Fleet.Source.Report.Complete.Error.self) {
            _ = try Fleet.Source.Report.Complete(report, expected: report.commitment)
        }
        #expect(status == .unmeasured)
        #expect(report.errors)
        #expect(Policy.advisory.code(status: status, errors: report.errors) == 2)
        #expect(Policy.strict.code(status: status, errors: report.errors) == 2)
    }

    @Test
    func `CI source summary names a clean report in one line`() {
        let lines = Fleet.CI.Command.Source.summary(`Policy Report`.report(), exitCode: 0)

        #expect(lines == ["rule codes ci source: clean (exit 0)"])
    }

    @Test
    func `CI source summary lists each finding by location, rule and message`() {
        let report = `Policy Report`.report(findings: [`Policy Report`.finding(.error)])
        let lines = Fleet.CI.Command.Source.summary(report, exitCode: 1)

        #expect(lines.first == "rule codes ci source: findings (exit 1)")
        #expect(lines.count == 2)
        #expect(lines[1] == `Policy Report`.file + ":1:1: error: [swift-format AlwaysUseLowerCamelCase] fixture finding")
    }

    @Test
    func `CI source summary keeps an incomplete report unmeasured with its reason`() {
        let report = `Policy Report`.report(findings: [`Policy Report`.finding(.error)], transportsControl: false)
        let lines = Fleet.CI.Command.Source.summary(report, exitCode: 2)

        #expect(lines.first == "rule codes ci source: UNMEASURED, the report is incomplete (exit 2)")
        #expect(lines.contains { $0.hasPrefix("unmeasured: incomplete report: ") })
        #expect(!lines.contains { $0.contains("clean") })
    }

    @Test
    func `CI source summary names an unmeasured engine and its reason`() {
        let report = `Policy Report`.report(
            unmeasured: [Fleet.Source.Reason(code: "malformed-output", detail: "Package.swift:83:23: expected value")]
        )
        let lines = Fleet.CI.Command.Source.summary(report, exitCode: 2)

        #expect(lines.first?.contains("UNMEASURED") == true)
        #expect(lines.contains("unmeasured: swift-format: malformed-output: Package.swift:83:23: expected value"))
        #expect(!lines.contains { $0.contains("clean") })
    }

    @Test
    func `CI source summary names the file and rule of an unmeasured observation`() {
        let reason = Fleet.Source.Reason(code: "unsupported-source-shape", detail: "unhandled target dependency '.money'")
        let report = `Policy Report`.report(unmeasured: [reason], unmeasuredObservation: reason)
        let lines = Fleet.CI.Command.Source.summary(report, exitCode: 2)

        #expect(
            lines.contains(
                "unmeasured: \(`Policy Report`.file): \(`Policy Report`.rule.token): unsupported-source-shape: unhandled target dependency '.money'"
            )
        )
        #expect(!lines.contains { $0.hasPrefix("unmeasured: swift-format: unsupported-source-shape") })
    }

    @Test
    func `CI source summary names what an artifact and a control found, and what was not measured of them`() {
        let path = `Policy Report`.path
        let found = Fleet.CI.Command.Source.summary(`Policy Report`.report(artifactFinding: true, controlFinding: true), exitCode: 1)
        #expect(
            found == [
                "rule codes ci source: findings (exit 1)", "\(path): [PolicyIdentity] fixture: fixture finding",
                "control fixture-control: fixture: fixture finding",
            ]
        )
        let reason = Fleet.Source.Reason(code: "gone", detail: "no file")
        let unmeasured = Fleet.CI.Command.Source.summary(`Policy Report`.report(unmeasuredEvidence: reason), exitCode: 2)
        #expect(unmeasured.contains("unmeasured: \(path): gone: no file"))
        #expect(unmeasured.contains("unmeasured: control fixture-control: gone: no file"))
    }

    @Test
    func `CI source summary names a finding without a path by its file`() {
        let finding = Fleet.Source.Finding(
            rule: `Policy Report`.rule,
            diagnostic: .init(location: .init(fileID: "M/A.swift", filePath: nil, line: 1, column: 1), severity: .error, identifier: "r", message: "m"),
            repair: .automatic
        )
        #expect(Fleet.CI.Command.Source.summary(`Policy Report`.report(findings: [finding]), exitCode: 1).last == "M/A.swift:1:1: error: [swift-format AlwaysUseLowerCamelCase] m")
    }

    @Test
    func `CI source summary caps its findings and counts what it omitted`() {
        let report = `Policy Report`.report(findings: [
            `Policy Report`.finding(.error, line: 1),
            `Policy Report`.finding(.warning, line: 2),
            `Policy Report`.finding(.note, line: 3),
        ])
        let lines = Fleet.CI.Command.Source.summary(report, exitCode: 1, limit: 1)

        #expect(lines.count == 3)
        #expect(lines.last == "2 more findings omitted; the JSON report on standard output has all 3")
    }

    @Test
    func `CI source help documents the one command and its exit statuses`() {
        let error = #expect(throws: Command.Error.self) {
            _ = try Command.parse(Fleet.CI.Command.Source.self, from: ["--help"], initial: .init())
        }
        if case .helpRequested? = error {
        } else {
            Issue.record("expected --help to request help, got \(String(describing: error))")
        }
        let usage = Fleet.CI.Command.Source.usage

        #expect(usage.contains("rule codes ci -- source --repository <owner/name> --revision <commit>"))
        #expect(usage.contains("--exit-policy <advisory|strict>"))
        #expect(usage.contains("2 when the report is incomplete (unmeasured)"))
        #expect(usage.contains("Invalid arguments exit 64"))
        #expect(usage.contains("standard error"))
    }

    @Test
    func `a clean report is one line that says CI would pass`() {
        let lines = Fleet.Application.Lint.lines(
            `Policy Report`.report(),
            root: `Policy Report`.root,
            overruns: [],
            subject: "rule-codes/iso-639@aaaaaaaaaaaa",
            exitCode: 0
        )
        #expect(
            lines == [
                "rule codes lint: rule-codes/iso-639@aaaaaaaaaaaa: clean; Quality · source would pass (exit 0)"
            ]
        )
    }

    @Test
    func `each finding is location, severity, rule and message, with errors last`() {
        let report = `Policy Report`.report(findings: [
            `Policy Report`.finding(.error, line: 1),
            `Policy Report`.finding(.warning, line: 2),
            `Policy Report`.finding(.note, line: 3),
            `Policy Report`.finding(.warning, line: 10),
        ])
        let lines = Fleet.Application.Lint.lines(
            report,
            root: `Policy Report`.root,
            overruns: [],
            subject: "rule-codes/iso-639@aaaaaaaaaaaa, working tree",
            exitCode: 1
        )
        #expect(
            lines == [
                "Sources/ISO639.swift:2:1: warning: [swift-format AlwaysUseLowerCamelCase] fixture finding",
                "Sources/ISO639.swift:3:1: note: [swift-format AlwaysUseLowerCamelCase] fixture finding",
                "Sources/ISO639.swift:10:1: warning: [swift-format AlwaysUseLowerCamelCase] fixture finding",
                "Sources/ISO639.swift:1:1: error: [swift-format AlwaysUseLowerCamelCase] fixture finding",
                "rule codes lint: rule-codes/iso-639@aaaaaaaaaaaa, working tree: 1 errors, 2 warnings, 1 notes, "
                    + "0 rules over their limit; Quality · source would fail (exit 1)",
            ]
        )
    }

    @Test
    func `a rule over its limit is listed and fails, though every finding is a warning`() {
        let overrun = "ratchet: rule-codes/iso-639 has 1 `fixture` findings, limit 0. Fix them; a limit doesn't rise."
        let lines = Fleet.Application.Lint.lines(
            `Policy Report`.report(findings: [`Policy Report`.finding(.warning)]),
            root: `Policy Report`.root,
            overruns: [overrun],
            subject: "rule-codes/iso-639@aaaaaaaaaaaa",
            exitCode: 1
        )
        #expect(lines.count == 3)
        #expect(lines[1] == overrun)
        #expect(lines[2].hasSuffix("0 errors, 1 warnings, 0 notes, 1 rules over their limit; Quality · source would fail (exit 1)"))
    }

    @Test
    func `artifact and control findings are errors of their own`() {
        let lines = Fleet.Application.Lint.lines(
            `Policy Report`.report(artifactFinding: true, controlFinding: true),
            root: `Policy Report`.root,
            overruns: [],
            subject: "rule-codes/iso-639@aaaaaaaaaaaa",
            exitCode: 1
        )
        #expect(lines.count == 3)
        #expect(lines[0] == "Sources/ISO639.swift: error: [PolicyIdentity] fixture: fixture finding")
        #expect(lines[1] == "control fixture-control: error: fixture: fixture finding")
        #expect(lines[2].contains("2 errors, 0 warnings, 0 notes"))
    }

    @Test
    func `an incomplete report says so, never that CI would pass`() {
        let report = `Policy Report`.report(
            unmeasured: [Fleet.Source.Reason(code: "malformed-output", detail: "Package.swift:83:23: expected value")]
        )
        let lines = Fleet.Application.Lint.lines(
            report,
            root: `Policy Report`.root,
            overruns: [],
            subject: "rule-codes/iso-639@aaaaaaaaaaaa",
            exitCode: 2
        )
        #expect(
            lines.first
                == "rule codes lint: rule-codes/iso-639@aaaaaaaaaaaa: UNMEASURED, the report is incomplete (exit 2)"
        )
        #expect(lines.contains("unmeasured: swift-format: malformed-output: Package.swift:83:23: expected value"))
        #expect(!lines.contains { $0.contains("would pass") })
    }

    @Test
    func `--changed shows the findings of the changed files and no other, and every control`() {
        typealias Lint = Fleet.Application.Lint
        let root = `Policy Report`.root
        let report = `Policy Report`.report(
            findings: [`Policy Report`.finding(.error, line: 1), `Policy Report`.finding(.warning, line: 2)],
            artifactFinding: true
        )

        let other: Set<Git.Path> = ["Sources/Other.swift"]
        #expect(!Lint.errors(in: report, root: root, only: other))
        #expect(
            Lint.lines(report, root: root, only: other, overruns: [], subject: "s", exitCode: 0)
                == ["rule codes lint: s: clean; Quality · source would pass (exit 0)"]
        )

        let same: Set<Git.Path> = [`Policy Report`.path]
        #expect(Lint.errors(in: report, root: root, only: same))
        let lines = Lint.lines(report, root: root, only: same, overruns: [], subject: "s", exitCode: 1)
        #expect(lines.count == 4)
        #expect(lines[3].contains("2 errors, 1 warnings, 0 notes"))

        let warned = `Policy Report`.report(findings: [`Policy Report`.finding(.warning)])
        #expect(!Lint.errors(in: warned, root: root, only: same))

        let control = `Policy Report`.report(controlFinding: true)
        #expect(Lint.errors(in: control, root: root, only: other))
        #expect(Lint.lines(control, root: root, only: other, overruns: [], subject: "s", exitCode: 1).count == 2)
    }

    @Test
    func `the changed files are the Swift files Git's status names, and those under a new directory`() {
        let changed = Fleet.Application.Lint.changed(
            ["Sources/A.swift", "Sources/New/", "README.md", "Sources/Gone.swift"],
            among: ["Package.swift", "README.md", "Sources/A.swift", "Sources/B.swift", "Sources/New/C.swift", "Sources/New/notes.md"]
        )
        #expect(changed == ["Sources/A.swift", "Sources/New/C.swift"])
    }

    @Test
    func `the changed files of a package in a subfolder are matched from the repository's root`() {
        #expect(
            Fleet.Application.Lint.changed(
                ["app/Tests/A.swift", "other/Tests/B.swift", "README.md"],
                among: ["Package.swift", "Tests/A.swift", "Tests/B.swift"],
                package: "app/"
            ) == ["Tests/A.swift"]
        )
        #expect(
            Fleet.Application.Lint.changed(["app/"], among: ["Package.swift", "Tests/A.swift"], package: "app/")
                == ["Package.swift", "Tests/A.swift"]
        )
        #expect(Fleet.Application.Lint.folder(of: "/r/app", in: "/r") == "app/")
        #expect(Fleet.Application.Lint.folder(of: "/r", in: "/r").isEmpty)
    }

    @Test
    func `CI source summary says in words what an incomplete report lacks`() {
        let report = `Policy Report`.report(
            unmeasured: [Fleet.Source.Reason(code: "malformed-output", detail: "fixture detail")]
        )
        let lines = Fleet.CI.Command.Source.summary(report, exitCode: 2)

        #expect(lines.contains { $0.hasPrefix("unmeasured: incomplete report: ") && $0.contains("an unmeasured verdict") })
    }

    @Test
    func `CI ends an unmeasured check apart from a refused package`() {
        let status = Fleet.CI.Command.status(of: .unmeasured("rule.codes answered 404"))
        #expect(status == 2)
        #expect(Fleet.CI.Command.status(of: .configuration("no placement array")) == 1)
    }
#endif
