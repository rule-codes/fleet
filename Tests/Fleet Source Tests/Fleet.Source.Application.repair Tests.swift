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
    struct `Fleet.Source.Application.repair Tests` {
        typealias Application = Fleet.Source.Application
        typealias Standing = Fleet.Repository.Standing

        static func text(of file: Swift.String) -> Swift.String {
            Swift.String(decoding: Fixture.readBytesIfPresent(file) ?? [], as: Swift.UTF8.self)
        }

        static func found(_ files: [Swift.String]) -> Swift.String { files.map { "\($0):1:1: error: [Spacing] a space\n" }.joined() }

        static func repair(
            _ prepared: Prepared,
            only: Swift.Set<Git.Path>? = nil,
            standing: Standing? = nil,
            rewriting: [Swift.String: Swift.String]
        ) async throws -> Fleet.Source.Repaired {
            prepared.tools.answers.withLock { answers in
                answers.format = { files in found(files.filter { text(of: $0).contains("  ") }) }
                answers.formatted = { file in
                    guard let output = rewriting.first(where: { file.hasSuffix($0.key) })?.value else { return .init(status: 2, output: "", diagnostics: "lost") }
                    return .init(status: 0, output: output, diagnostics: "")
                }
            }
            let preparation = try await prepared.prepare()
            return try await Application(process: prepared.tools.process, standing: standing)
                .repair(subject: prepared.subject(), bundle: .rule, only: only, preparation: preparation)
        }

        @Test
        func `a rewrite that may not be applied is declined with its reason, and a file that may not change is passed over`() async throws {
            let files = [
                "Sources/A/Broken.swift": "enum  A {}\n", "Sources/A/Literal.swift": "let a =  \"b\"\n", "Sources/A/Public.swift": "public  struct P {}\n",
                "Sources/A/Same.swift": "enum  S {}\n", "Sources/A/Kept.swift": "enum  K {}\n", "Sources/Generated/G.swift": "enum  G {}\n",
                "Sources/A/Lost.swift": "enum  L {}\n",
            ]
            let prepared = try Prepared(files)
            var upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/A/Public.swift", text: "public  struct P {}\n")])
            upstream.kept = ["Sources/A/Kept.swift"]
            let repaired = try await Self.repair(
                prepared,
                standing: .init(kind: "fork", upstream: upstream),
                rewriting: [
                    "Broken.swift": "enum A {\n", "Literal.swift": "let a = \"c\"\n", "Public.swift": "struct P {}\n", "Same.swift": "enum  S {}\n",
                    "Kept.swift": "enum K {}\n", "G.swift": "enum G {}\n",
                ]
            )
            #expect(repaired.rewritten.isEmpty)
            #expect(
                repaired.declined == [
                    .init(file: "Sources/A/Broken.swift", reason: Application.unparsed(rule: "swift-format", file: "Sources/A/Broken.swift")),
                    .init(file: "Sources/A/Literal.swift", reason: Application.altering(rule: "swift-format")),
                    .init(file: "Sources/A/Lost.swift", reason: "swift-format could not rewrite it: status 2; stderr: lost"),
                    .init(file: "Sources/A/Public.swift", reason: Application.kept(rule: "swift-format")),
                ]
            )
            for (name, text) in files { #expect(prepared.text(name) == text) }
        }

        @Test
        func `with files named, no other is rewritten or declined`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum  A {}\n", "Sources/A/B.swift": "enum  B {}\n", "Sources/A/C.swift": "enum  C {}\n"])
            let repaired = try await Self.repair(prepared, only: ["Sources/A/A.swift"], rewriting: ["A.swift": "enum A {}\n", "B.swift": "enum B {}\n"])
            #expect(repaired.rewritten == ["Sources/A/A.swift"] && repaired.declined.isEmpty)
            #expect(prepared.text("Sources/A/B.swift") == "enum  B {}\n")
        }

        @Test
        func `a rewrite stays when another is taken back, and each repair names its lines`() async throws {
            let prepared = try Prepared([
                "Sources/A/A.swift": "enum  A {}\n", "Sources/A/B.swift": "struct S {}\nenum  B {}\n", "Sources/A/C.swift": "enum  C {}\n", "Sources/A/D.swift": "enum  D {}\n",
            ])
            let rewriting = ["A.swift": "enum A {}\n", "B.swift": "struct S {}\nenum B {}\n", "C.swift": "enum  C  {}\n", "D.swift": "enum D {}\n"]
            let preparation = try await prepared.prepare()
            prepared.tools.answers.withLock { answers in
                answers.format = { files in
                    let taken = files.contains { $0.hasSuffix("C.swift") && Self.text(of: $0) == "enum  C {}\n" }
                    return Self.found(files.filter { Self.text(of: $0).contains("  ") || (taken && Self.text(of: $0) == "enum D {}\n") })
                }
                answers.formatted = { file in .init(status: 0, output: rewriting.first { file.hasSuffix($0.key) }?.value ?? "", diagnostics: "") }
            }
            let repaired = try await Application(process: prepared.tools.process).repair(subject: prepared.subject(), bundle: .rule, preparation: preparation)
            #expect(repaired.rewritten == ["Sources/A/A.swift", "Sources/A/B.swift"])
            #expect(repaired.declined.map(\.file) == ["Sources/A/C.swift", "Sources/A/D.swift"])
            #expect(
                repaired.repairs == [
                    .init(rule: "swift-format", file: "Sources/A/A.swift", lines: [1]), .init(rule: "swift-format", file: "Sources/A/B.swift", lines: [2]),
                ]
            )
        }

        @Test
        func `a swift-format that did not measure ends the repair, on the package and on its copy`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum  A {}\n"])
            let preparation = try await prepared.prepare()
            func refusal() async throws -> Swift.String {
                let error = await #expect(throws: Fleet.Error.self) {
                    try await Application(process: prepared.tools.process).repair(subject: prepared.subject(), bundle: .rule, preparation: preparation)
                }
                return try #require(error).description
            }
            prepared.tools.answers.withLock { $0.format = { _ in "nonsense" } }
            #expect(try await refusal() == "swift-format did not measure: malformed-output: nonsense")
            prepared.tools.answers.withLock { answers in
                answers.format = { files in files.contains { $0.contains("/.source/repair/") } ? "nonsense" : Self.found(files.filter { $0.hasSuffix("A.swift") }) }
                answers.formatted = { _ in .init(status: 0, output: "enum A {}\n", diagnostics: "") }
            }
            #expect(try await refusal() == "swift-format did not measure the staged repair: malformed-output: nonsense")
            #expect(!Fixture.exists("\(prepared.root)/.source/repair"))
            #expect(prepared.text("Sources/A/A.swift") == "enum  A {}\n")
        }

        @Test
        func `a package that changes under the repair is left as it is`() async throws {
            let prepared = try Prepared(["Sources/A/A.swift": "enum  A {}\n"])
            let preparation = try await prepared.prepare()
            let subject = try prepared.subject()
            let file = "\(prepared.root)/Sources/A/A.swift"
            prepared.tools.answers.withLock { answers in
                answers.format = { files in Self.found(files.filter { Self.text(of: $0).contains("  ") }) }
                answers.formatted = { _ in
                    Fixture.createFile(file, contents: Swift.Array("enum  B {}\n".utf8))
                    return .init(status: 0, output: "enum A {}\n", diagnostics: "")
                }
            }
            func refusal() async -> Swift.String? {
                await #expect(throws: Fleet.Error.self) {
                    try await Application(process: prepared.tools.process).repair(subject: subject, bundle: .rule, preparation: preparation)
                }?.description
            }
            #expect(await refusal()?.hasPrefix("source repair could not be staged: stale-sources: ") == true)
            #expect(prepared.text("Sources/A/A.swift") == "enum  B {}\n")
            prepared.tools.answers.withLock { answers in
                answers.format = { _ in
                    Fixture.discard(file)
                    return Self.found([file])
                }
            }
            #expect(await refusal()?.hasPrefix("cannot read Sources/A/A.swift: read: Sources/A/A.swift: ") == true)
        }

        @Test
        func `a plan that refuses is not applied`() async throws {
            let subject = Fleet.Source.Subject(identity: "rule-codes/example", root: "/w", artifacts: [])
            let sources = Fleet.Source.Files.digest([])
            let plan = Fleet.Source.Repair.Plan(
                subject: try subject.binding,
                profile: .init("p"),
                sources: sources,
                operations: [],
                refusals: [.init(.init(code: "c", detail: "the detail"))],
                postconditions: []
            )
            let message = await Folder.message { () throws(Fleet.Error) in
                try Application.apply(plan, to: subject, profile: .init("p"), sources: sources, files: Application.files(root: "/w"))
            }
            #expect(message == "source repair was not applied: repair-refusal: the detail")
        }

        static func measurement(_ engine: Swift.String, _ findings: [Fleet.Source.Finding], suppressions: [Fleet.Source.Finding] = []) -> Fleet.Source.Measurement {
            .init(
                engine: .init(engine),
                subject: .init(identity: "rule-codes/example", root: "/w", artifacts: []),
                rules: .init(active: [], applicable: []),
                files: [],
                suppressions: suppressions,
                repairs: [.init(file: "/s/A.swift", rule: .init(engine: .init(engine), token: "r"), disposition: .edits([.delete(path: "A.swift")]))],
                verdict: findings.isEmpty ? .clean : .findings(findings)
            )
        }

        static func findings(_ measurement: Fleet.Source.Measurement) -> [Fleet.Source.Finding]? {
            switch measurement.verdict {
            case .clean: []
            case .findings(let findings): findings
            case .unmeasured, .notRequested: nil
            }
        }

        @Test
        func `what the copy says of its own files moves to the package, and the rest stays`() {
            let subject = Fleet.Source.Subject(identity: "rule-codes/example", root: "/w/", artifacts: [])
            let clean = Application.relocated(Self.measurement("swift-format", []), from: "/s/", to: subject)
            #expect(Self.findings(clean) == [])
            #expect(clean.repairs.map(\.file) == ["/w/A.swift"])
            #expect(clean.repairs.map(\.disposition) == [.edits([.delete(path: "A.swift")])])
            let rule = Fleet.Source.Check.ID(engine: .init("swift-format"), token: "r")
            let found = [`Fleet.Source.Application.Edit Tests`.finding(rule, at: "/s/A.swift"), `Fleet.Source.Application.Edit Tests`.finding(rule, at: "/x/A.swift")]
            let moved = Application.relocated(Self.measurement("swift-format", found), from: "/s", to: subject)
            #expect(Self.findings(moved) == ([`Fleet.Source.Application.Edit Tests`.finding(rule, at: "/w/A.swift"), `Fleet.Source.Application.Edit Tests`.finding(rule, at: "/x/A.swift")]))
        }

        static func unplaced(_ engine: Swift.String, _ token: Swift.String, at file: Swift.String) -> Fleet.Source.Finding {
            .init(
                rule: .init(engine: .init(engine), token: token),
                diagnostic: .init(location: .init(fileID: file, filePath: nil, line: 3, column: 1), severity: .error, identifier: token, message: ""),
                repair: .automatic
            )
        }

        @Test
        func `a finding that names its file without a path is judged by that name`() {
            let linter = Self.measurement("swift-linter", [], suppressions: [Self.unplaced("swift-linter", "xctest import", at: "A.swift")])
            let swiftLint = Self.measurement("swiftlint", [Self.unplaced("swiftlint", "no_xctest_import", at: "A.swift")])
            #expect(Application.following([linter, swiftLint], root: "/w/").map(Self.findings) == [[], []])

            var upstream = Standing.Upstream()
            upstream.kept = ["K.swift"]
            let application = Application(process: Tools().process, standing: .init(kind: "fork", upstream: upstream))
            let findings = [Self.unplaced("swiftlint", "duplicate_imports", at: "Gone.swift"), Self.unplaced("swiftlint", "duplicate_imports", at: "K.swift")]
            let passed = application.passing([Self.measurement("swiftlint", findings)], root: "/no/such/folder/")
            #expect(passed.map(Self.findings) == [[findings[0]]])
            #expect(passed.flatMap(\.suppressions) == [findings[1]])
        }

        @Test
        func `an import that another branch repeats and a shorthand that names another type are no findings`() throws {
            let folder = try Folder()
            try folder.write(
                "#if A\nimport P\n#else\nimport P\n#endif\nimport Q\nimport Q\nlet other = MemoryLayout<Array::Array<Int>>.stride\nlet plain: Array<Int> = []\n",
                to: "A.swift"
            )
            func finding(_ token: Swift.String, _ line: Swift.UInt, _ column: Swift.UInt = 1) -> Fleet.Source.Finding {
                .init(
                    rule: .init(engine: .init("swiftlint"), token: token),
                    diagnostic: .init(
                        location: .init(fileID: "A.swift", filePath: "\(folder.path)/A.swift", line: .init(line), column: .init(_unchecked: .init(column))),
                        severity: .error,
                        identifier: token,
                        message: ""
                    ),
                    repair: .automatic
                )
            }
            let none = [finding("duplicate_imports", 4), finding("syntactic_sugar", 8, 26)]
            let found = [finding("duplicate_imports", 7), finding("syntactic_sugar", 9, 12), finding("colon", 1)]
            let passed = Application(process: Tools().process).passing([Self.measurement("swiftlint", none + found)], root: "\(folder.path)/")
            #expect(passed.map(Self.findings) == [found])
            #expect(passed.flatMap(\.suppressions) == none)
        }

        @Test
        func `a fork's upstream declaration passes the rules of swift-linter and the spellings of swift-format, not a like name of SwiftLint`() throws {
            let text = "public class Text {\n    public func each(_ body: (Int) -> ()) {}\n}\n"
            let folder = try Folder()
            try folder.write(text, to: "Sources/Fixture/Text.swift")
            let upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/Fixture/Text.swift", text: text)])
            let application = Application(process: Tools().process, standing: .init(kind: "fork", upstream: upstream))
            func findings(_ engine: Swift.String, _ token: Swift.String, _ identifier: Swift.String) -> [Fleet.Source.Finding]? {
                let finding = Fleet.Source.Finding(
                    rule: .init(engine: .init(engine), token: token),
                    diagnostic: .init(
                        location: .init(fileID: "", filePath: "\(folder.path)/Sources/Fixture/Text.swift", line: 2, column: 39),
                        severity: .error,
                        identifier: identifier,
                        message: ""
                    ),
                    repair: .automatic
                )
                return application.passing([Self.measurement(engine, [finding])], root: "\(folder.path)/").first.flatMap(Self.findings)
            }
            #expect(findings("swift-linter", "raw concept", "raw concept") == [])
            #expect(findings("swift-format", "format", "NoVoidReturnOnFunctionSignature") == [])
            #expect(findings("swiftlint", "raw concept", "raw concept")?.count == 1)
            #expect(findings("swiftlint", "syntactic_sugar", "syntactic_sugar") == [])
        }
    }
#endif
