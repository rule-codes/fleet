#if Command
    package import Command
    import Console
    import File_System
    import JSON
    import Process
    import Process_Current
    package import Fleet
    package import Fleet_Standard

    extension Fleet.Application {
        package struct Standard: Sendable, Command::Command.`Protocol` {
            package var text: Swift.String
            package var build: Swift.String
            package var json: Swift.Bool

            package init(text: Swift.String = "", build: Swift.String = ".build", json: Swift.Bool = false) {
                self.text = text
                self.build = build
                self.json = json
            }
        }
    }

    extension Fleet.Application.Standard {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "standard",
                abstract: "Say which clauses of its standard the package shows with code and a test, and which it leaves out.",
                discussion: """
                    Run it in a package directory (rule-codes/Issues#303). A package asks for it with the file \
                    \(Fleet::Fleet.Standard.file); without that file nothing is judged. The file names the document and says of \
                    every clause that it is shown or left out:

                    {"document": "RFC 4180",
                     "shown": [{"clauses": ["section 2", "rule file"], "code": ["IETF.RFC.4180.Document"], "tests": ["rule 1"]}],
                     "left out": [{"clauses": ["section 1"], "reason": "advice", "why": "…"}]}

                    The clauses of an RFC are read from its text at rfc-editor.org: every numbered section and appendix with \
                    text of its own, and every rule of its grammar. References, thanks and addresses are not counted. For a \
                    document that is not an RFC, or an RFC in which no clause is found, \"list\" holds the clauses, each with \
                    \"clause\" and \"says\", in the author's own words. Code is a public type, function, computed property or \
                    enum case by its full name without backticks (for a stored property, name its type); a test is the name of its function, with its suite and a slash before it \
                    where two tests share it. The reasons are \"obsolete\" and \"advice\" (with \"why\"), \"another package\" \
                    (with \"package\") and \"not done yet\" (with \"issue\", an open one, as owner/name#number).

                    It builds the tests with coverage and runs the tests of each entry alone. An entry is shown when each of \
                    its tests passed and they ran each declaration it names; one that holds no code to run, such as an enum \
                    case, only has to exist. It cannot say that a test checks what the clause asks: that is read by a person. \
                    Without --json it prints each finding and the totals; with it, one JSON object per finding and one with \
                    the totals. The exit status is 0 when every clause is shown or left out, or the package does not ask; 1 \
                    when there is a finding, and 2 when it could not run. The tests are run on Linux.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.text,
                    name: .long(.literal("text")),
                    placeholder: "file",
                    help: .init(abstract: "The text of the RFC (default: the one at rfc-editor.org).")
                )
                Command::Command.Option(
                    \.build,
                    name: .long(.literal("build")),
                    placeholder: "directory",
                    help: .init(abstract: "The build directory (default: .build).")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per finding, and one with the totals.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await judged()
            } catch {
                Console.Output.error("rule codes standard: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func judged() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let file = try Fleet.Application.Compose.path(Fleet::Fleet.Standard.file)
            guard File.System.Stat.exists(at: file) else {
                print(json ? JSON.object([("state", .string("not asked"))]).serialize() : "not asked: \(Fleet::Fleet.Standard.file) is not there")
                return 0
            }
            let standard = try Fleet::Fleet.Standard(parsing: Fleet.Application.Rename.text(at: file))
            let verdict = Fleet::Fleet.Standard.Verdict(
                standard,
                text: try await document(standard),
                evidence: try await Trial.built(in: build).evidence(for: standard)
            )
            for line in Self.lines(verdict, document: standard.document, json: json) { print(line) }
            return verdict.isGreen ? 0 : 1
        }

        private func document(_ standard: Fleet::Fleet.Standard) async throws(Fleet::Fleet.Error) -> Swift.String? {
            if !text.isEmpty { return try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(text)) }
            guard let number = standard.number else { return nil }
            let place = "https://www.rfc-editor.org/rfc/rfc\(number).txt"
            let read = try await Fleet.Application.Sweep.Lint.run(["curl", "--silent", "--show-error", "--fail", "--location", "--max-time", "60", place])
            guard read.code == 0 else { throw .process("cannot read \(place): \(read.err)") }
            return read.out
        }

        package static func lines(_ verdict: Fleet::Fleet.Standard.Verdict, document: Swift.String, json: Swift.Bool) -> [Swift.String] {
            let state = verdict.isGreen ? "green" : "red"
            guard json else {
                let total =
                    "\(state): \(document) has \(verdict.clauses) clauses: \(verdict.shown) shown, \(verdict.leftOut) left out, "
                    + "\(verdict.later) not done yet; \(verdict.findings.count) findings"
                return verdict.findings.map(\.description) + [total]
            }
            return verdict.findings.map { JSON.object([("finding", .string($0.description))]).serialize() } + [
                JSON.object([
                    ("document", .string(document)), ("state", .string(state)), ("clauses", .number(verdict.clauses)), ("shown", .number(verdict.shown)),
                    ("left out", .number(verdict.leftOut)), ("not done yet", .number(verdict.later)), ("findings", .number(verdict.findings.count)),
                ]).serialize()
            ]
        }
    }
#endif
