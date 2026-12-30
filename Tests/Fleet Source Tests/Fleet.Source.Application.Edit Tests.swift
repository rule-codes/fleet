#if Command
    import File_System
    import Fleet
    import Fleet_Source_Policy
    import Git
    import Source_Measurement
    import Source_Profile
    import Source_Repair
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Source

    @Suite(.tested, .hang)
    struct `Fleet.Source.Application.Edit Tests` {
        typealias Edit = Fleet.Source.Repair.Evidence.Edit
        typealias Standing = Fleet.Repository.Standing

        struct Judgement: Swift.Sendable {
            var findings: [(file: Swift.String, rule: Swift.String)] = []
            var repairs: [(file: Swift.String, rule: Swift.String, edits: [Edit])] = []
            var excused: [(file: Swift.String, rule: Swift.String)] = []
            var unmeasured: Fleet.Source.Reason?
        }

        static func finding(_ rule: Fleet.Source.Check.ID, at file: Swift.String) -> Fleet.Source.Finding {
            .init(
                rule: rule,
                diagnostic: .init(
                    location: .init(fileID: file, filePath: file.isEmpty ? nil : "\(file)", line: 1, column: 1),
                    severity: .error,
                    identifier: rule.token,
                    message: "found"
                ),
                repair: .automatic
            )
        }

        static func linter(_ judge: @escaping @Sendable (_ text: (Swift.String) -> Swift.String?) -> Judgement) -> Fleet.Source.Engine.Driver {
            let id = Fleet.Source.Engine.ID("swift-linter")
            return .init(
                id: id,
                measure: { subject, engine in
                    let judged = judge { name in
                        Fixture.readBytesIfPresent("\(subject.root)/\(name)").map { Swift.String(decoding: $0, as: Swift.UTF8.self) }
                    }
                    func file(_ name: Swift.String) -> Swift.String { name.isEmpty || name.hasPrefix("/") ? name : "\(subject.root)/\(name)" }
                    let found = judged.findings.map { finding(.init(engine: id, token: $0.rule), at: file($0.file)) }
                    return .init(
                        engine: id,
                        subject: subject,
                        rules: .init(active: engine.rules, applicable: engine.rules),
                        files: [],
                        suppressions: judged.excused.map { finding(.init(engine: id, token: $0.rule), at: file($0.file)) },
                        repairs: judged.repairs.map { .init(file: file($0.file), rule: .init(engine: id, token: $0.rule), disposition: .edits($0.edits)) },
                        verdict: judged.unmeasured.map { .unmeasured([$0]) } ?? (found.isEmpty ? .clean : .findings(found))
                    )
                },
                repair: { _, _ in .init(edits: []) }
            )
        }

        static func mend(
            _ prepared: Prepared,
            paths more: [Git.Path] = [],
            standing: Standing? = nil,
            linter: Fleet.Source.Engine.Driver = linter { _ in .init() }
        ) async throws -> Fleet.Source.Repaired {
            let preparation = try await prepared.prepare()
            let subject = try prepared.subject()
            return try await Fleet.Source.Application(process: prepared.tools.process, standing: standing, linter: linter).mend(
                subject: subject,
                bundle: .rule,
                paths: subject.paths(of: .swift) + more,
                preparation: preparation
            )
        }

        @Test
        func `a finding outside the package, or without a file, asks for no repair`() async throws {
            let prepared = try Prepared()
            let linter = Self.linter { _ in
                .init(
                    findings: [("/elsewhere/A.swift", "a"), ("", "a")],
                    repairs: [("/elsewhere/A.swift", "a", [.rewrite(path: "Sources/A/A.swift", contents: "enum B {}\n")])]
                )
            }
            #expect(try await Self.mend(prepared, linter: linter) == .init(rewritten: [], declined: []))
        }

        @Test
        func `a linter that did not measure ends the repair with its reason`() async throws {
            let prepared = try Prepared()
            let linter = Self.linter { _ in .init(unmeasured: .init(code: "why", detail: "so")) }
            let error = await #expect(throws: Fleet.Error.self) { try await Self.mend(prepared, linter: linter) }
            #expect(error?.description == "swift-linter did not measure the staged repair: why: so")
        }

        @Test
        func `a repair that deletes a file and makes two takes it out of the package and adds them`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum A {}\nenum B {}\n"])
            let linter = Self.linter { text in
                guard text("Sources/A/A.swift") != nil else { return .init() }
                return .init(
                    findings: [("Sources/A/A.swift", "a")],
                    repairs: [
                        (
                            "Sources/A/A.swift", "a",
                            [
                                .delete(path: "Sources/A/A.swift"), .create(path: "Sources/A/D.swift", contents: "enum B {}\n"),
                                .create(path: "Sources/A/C.swift", contents: "enum A {}\n"),
                            ]
                        )
                    ]
                )
            }
            let repaired = try await Self.mend(prepared, linter: linter)
            #expect(repaired.deleted == ["Sources/A/A.swift"])
            #expect(repaired.added == ["Sources/A/C.swift", "Sources/A/D.swift"])
            #expect(repaired.rewritten.isEmpty && repaired.moved.isEmpty && repaired.declined.isEmpty)
            #expect(repaired.repairs.map(\.file) == ["Sources/A/A.swift", "Sources/A/C.swift", "Sources/A/D.swift"])
            #expect(prepared.text("Sources/A/A.swift") == nil && prepared.text("Sources/A/D.swift") == "enum B {}\n")
        }

        @Test
        func `a repair of a file that an earlier repair moved waits for the next round`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum BAD {}\n"])
            let linter = Self.linter { text in
                let moved = text("Sources/A/B.swift") != nil
                let file = moved ? "Sources/A/B.swift" : "Sources/A/A.swift"
                var judged = Judgement()
                if !moved {
                    judged.findings.append((file, "a"))
                    judged.repairs.append((file, "a", [.move(from: file, to: "Sources/A/B.swift")]))
                }
                if text(file)?.contains("BAD") == true {
                    judged.findings.append((file, "b"))
                    judged.repairs.append((file, "b", [.rewrite(path: file, contents: "enum GOOD {}\n")]))
                }
                return judged
            }
            let repaired = try await Self.mend(prepared, linter: linter)
            #expect(repaired.declined.isEmpty)
            #expect(prepared.text("Sources/A/A.swift") == nil && prepared.text("Sources/A/B.swift") == "enum GOOD {}\n")
        }

        static func proposing(_ edits: [Edit]) -> Fleet.Source.Engine.Driver {
            linter { _ in .init(findings: [("Sources/A/A.swift", "a")], repairs: [("Sources/A/A.swift", "a", edits)]) }
        }

        static let kept: Standing.Upstream = {
            var upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/A/A.swift", text: "public struct A {}\n")])
            upstream.kept = ["Sources/A/K.swift"]
            return upstream
        }()

        @Test(
            arguments: [
                ([.rewrite(path: "Sources/A/N.swift", contents: "")], "the repair of 'a' cannot be applied: Sources/A/N.swift is not there to rewrite"),
                (
                    [.create(path: "Sources/Generated/G.swift", contents: "")],
                    "the repair of 'a' would change Sources/Generated/G.swift, which a generator writes, and was not applied"
                ),
                (
                    [.rewrite(path: "Sources/A/K.swift", contents: "enum L {}\n")],
                    "the repair of 'a' would change Sources/A/K.swift, which the fork keeps as its upstream has it, and was not applied"
                ),
                (
                    [.rewrite(path: "Sources/A/A.swift", contents: "enum A {}\n")],
                    "the repair of 'a' would remove or change a public declaration of the fork's upstream and was not applied"
                ),
            ] as [([Edit], Swift.String)]
        )
        func `a repair that cannot or may not be applied is declined with its reason`(edits: [Edit], reason: Swift.String) async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "public struct A {}\n", "Sources/A/K.swift": "enum K {}\n"])
            let repaired = try await Self.mend(prepared, standing: .init(kind: "fork", upstream: Self.kept), linter: Self.proposing(edits))
            #expect(repaired == .init(rewritten: [], declined: [.init(file: "Sources/A/A.swift", reason: reason)]))
            #expect(prepared.text("Sources/A/A.swift") == "public struct A {}\n")
        }

        @Test
        func `only the files Git can read are copied, never the preparation, and a source file must be there`() async throws {
            let prepared = try Prepared(named: ".hidden")
            let linter = Self.linter { text in
                .init(unmeasured: text(".source/receipt.json") == nil && text("notes.txt") == nil && text(".gitignore") != nil ? nil : .init(code: "copied", detail: ""))
            }
            let repaired = try await Self.mend(prepared, paths: ["notes.txt", ".gitignore", ".source/receipt.json"], linter: linter)
            #expect(!repaired.changed)

            let preparation = try await prepared.prepare()
            let subject = try prepared.subject()
            try Fixture.remove("\(prepared.root)/Sources/A/A.swift")
            let error = await #expect(throws: Fleet.Error.self) {
                try await Fleet.Source.Application(process: prepared.tools.process, linter: linter)
                    .mend(subject: subject, bundle: .rule, paths: subject.paths(of: .swift), preparation: preparation)
            }
            #expect(error?.description == "cannot read Sources/A/A.swift")
        }

        @Test
        func `a SwiftLint that fails to correct says so and changes nothing`() async throws {
            let prepared = try Prepared()
            prepared.tools.answers.withLock { answers in
                answers.fix = { arguments in
                    for file in arguments where file.hasSuffix("A.swift") { Fixture.createFile(file, contents: Swift.Array("enum B {}\n".utf8)) }
                    return 2
                }
            }
            let repaired = try await Self.mend(prepared)
            #expect(repaired == .init(rewritten: [], declined: [.init(file: "swiftlint --fix", reason: "SwiftLint corrected nothing: status 2: swiftlint said so")]))
        }

        @Test(arguments: [("[]", "swiftlint"), ("[{\"rule_id\": \"colon\", \"file\": \"FILE\"}, {\"rule_id\": \"mark\", \"file\": \"FILE\"}]", "colon, mark")])
        func `a correction that no longer parses is taken back, under the rules that asked for it`(output: Swift.String, rule: Swift.String) async throws {
            let prepared = try Prepared()
            prepared.tools.answers.withLock { answers in
                answers.lint = { files in Fixture.replacingAll("FILE", with: files.first { $0.hasSuffix("A.swift") } ?? "", in: output) }
                answers.fix = { arguments in
                    for file in arguments where file.hasSuffix("A.swift") { Fixture.createFile(file, contents: Swift.Array("enum A {\n".utf8)) }
                    return 0
                }
            }
            let repaired = try await Self.mend(prepared)
            let reason = "the repair of '\(rule)' left Sources/A/A.swift with Swift that does not parse and was taken back"
            #expect(repaired == .init(rewritten: [], declined: [.init(file: "Sources/A/A.swift", reason: reason)]))
        }

        @Test
        func `a correction is named by its rules, or as SwiftLint's where it named none`() async throws {
            let prepared = try Prepared()
            prepared.tools.answers.withLock { answers in
                answers.fix = { arguments in
                    for file in arguments where file.hasSuffix("A.swift") { Fixture.createFile(file, contents: Swift.Array("enum A { }\n".utf8)) }
                    return 0
                }
            }
            let repaired = try await Self.mend(prepared)
            #expect(repaired.rewritten == ["Sources/A/A.swift"])
            #expect(repaired.repairs == [.init(rule: "swiftlint", file: "Sources/A/A.swift", lines: [1])])
        }

        @Test
        func `a superfluous directive is taken out, but not from a generated file, nor where the rest no longer parses`() async throws {
            let directive = "// swiftlint:disable:next colon\n"
            let prepared = try Prepared([
                "Sources/A/A.swift": directive + "enum A {}\n", "Sources/A/B.swift": "let b = \"\"\"\n    a \\\n    // swiftlint:disable:next colon\n    \"\"\"\n",
                "Sources/A/C.swift": "enum C {}\n", "Sources/Generated/G.swift": directive + "enum G {}\n",
            ])
            prepared.tools.answers.withLock { answers in
                answers.lint = { files in
                    let folder = files.first { $0.hasSuffix("/Package.swift") }?.dropLast("Package.swift".count) ?? ""
                    let records = [("A/A", 1), ("A/B", 3), ("A/C", 1), ("Generated/G", 1)].map { name, line in
                        "{\"rule_id\": \"superfluous_disable_command\", \"line\": \(line), \"reason\": \"rule 'colon' did not\", \"file\": \"\(folder)Sources/\(name).swift\"}"
                    }
                    return "[\(records.joined(separator: ","))]"
                }
            }
            let repaired = try await Self.mend(prepared)
            #expect(repaired.rewritten == ["Sources/A/A.swift"])
            #expect(repaired.repairs == [.init(rule: "superfluous_disable_command", file: "Sources/A/A.swift", lines: [1])])
            #expect(prepared.text("Sources/A/A.swift") == "enum A {}\n")
            #expect(
                repaired.declined == [
                    .init(
                        file: "Sources/A/B.swift",
                        reason: "the repair of 'superfluous_disable_command' left Sources/A/B.swift with Swift that does not parse and was taken back"
                    )
                ]
            )
        }

        @Test
        func `a preparation for another package is refused by that name`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let subject = try prepared.subject()
            let other = Fleet.Source.Subject(identity: "rule-codes/other", root: subject.root, artifacts: subject.artifacts)
            let message = await Folder.message { () async throws(Fleet.Error) in
                _ = try await Fleet.Source.Application(process: prepared.tools.process, linter: Self.linter { _ in .init() })
                    .mend(subject: other, bundle: .rule, paths: other.paths(of: .swift), preparation: preparation)
            }
            #expect(message == "source preparation is for another subject than rule-codes/other")
        }

        @Test
        func `a repair that clears nothing is not tried again, so another repair of its file gets its turn`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum BAD {}\n"])
            let linter = Self.linter { text in
                guard let bad = text("Sources/A/A.swift")?.contains("BAD"), bad else { return .init(findings: [("Sources/A/A.swift", "a")]) }
                return .init(
                    findings: [("Sources/A/A.swift", "a"), ("Sources/A/A.swift", "b")],
                    repairs: [
                        ("Sources/A/A.swift", "a", [.rewrite(path: "Sources/A/A.swift", contents: "enum BAD { }\n")]),
                        ("Sources/A/A.swift", "b", [.rewrite(path: "Sources/A/A.swift", contents: "enum GOOD {}\n")]),
                    ]
                )
            }
            let repaired = try await Self.mend(prepared, linter: linter)
            #expect(prepared.text("Sources/A/A.swift") == "enum GOOD {}\n")
            #expect(repaired.declined == [.init(file: "Sources/A/A.swift", reason: "the repair of 'a' cleared no finding and was taken back")])
        }

        @Test
        func `a finding that is suppressed in one file leaves the repair of another alone`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum BAD {}\n", "Sources/A/B.swift": "enum B {}\n"])
            let linter = Self.linter { text in
                guard text("Sources/A/A.swift")?.contains("BAD") == true else { return .init(excused: [("Sources/A/B.swift", "a")]) }
                return .init(
                    findings: [("Sources/A/A.swift", "a")],
                    repairs: [("Sources/A/A.swift", "a", [.rewrite(path: "Sources/A/A.swift", contents: "enum GOOD {}\n")])],
                    excused: [("Sources/A/B.swift", "a")]
                )
            }
            let repaired = try await Self.mend(prepared, linter: linter)
            #expect(repaired.rewritten == ["Sources/A/A.swift"] && repaired.declined.isEmpty)
        }

        @Test
        func `an escaped character is a repair of its rule, and the copy that was repaired is gone afterwards`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "let a = 1\nlet b = \"a\u{200B}b\"\n"])
            let copied = Mutex<Swift.String?>(nil)
            prepared.tools.answers.withLock { answers in
                answers.lint = { files in
                    guard let file = files.first(where: { $0.hasSuffix("A.swift") }) else { return "[]" }
                    copied.withLock { $0 = file }
                    return "[{\"rule_id\": \"invisible_character\", \"file\": \"\(file)\"}]"
                }
            }
            let repaired = try await Self.mend(prepared)
            #expect(repaired.repairs == [.init(rule: "invisible_character", file: "Sources/A/A.swift", lines: [2])])
            let seen = copied.withLock { $0 }
            let copy = try #require(seen)
            #expect(!Fixture.exists(Fixture.parent(of: "\(copy.dropLast("/Sources/A/A.swift".count))")))
        }

        @Test
        func `after a correction that no longer parses SwiftLint reads the file as it was`() async throws {
            let prepared = try Prepared()
            let read = Mutex<Swift.String?>(nil)
            prepared.tools.answers.withLock { answers in
                answers.lint = { files in
                    for file in files where file.hasSuffix("A.swift") {
                        read.withLock { $0 = Fixture.readBytesIfPresent(file).map { Swift.String(decoding: $0, as: Swift.UTF8.self) } }
                    }
                    return "[]"
                }
                answers.fix = { arguments in
                    for file in arguments where file.hasSuffix("A.swift") { Fixture.createFile(file, contents: Swift.Array("enum A {\n".utf8)) }
                    return 0
                }
            }
            _ = try await Self.mend(prepared)
            let seen = read.withLock { $0 }
            #expect(seen == "enum A {}\n")
        }
    }
#endif
