#if Command
    internal import Cardinal
    package import Command
    import Console
    import File_System
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Counted
    package import Fleet_Standard

    extension Fleet.Application {
        package struct Standard: Sendable, Command::Command.`Protocol` {
            package var text: Swift.String
            package var build: Swift.String
            package var json: Swift.Bool
            package var list: Swift.Bool
            package var repository: Swift.String
            package var inventory: Swift.String

            package init(
                text: Swift.String = "",
                build: Swift.String = ".build",
                json: Swift.Bool = false,
                list: Swift.Bool = false,
                repository: Swift.String = "",
                inventory: Swift.String = ""
            ) {
                self.text = text
                self.build = build
                self.json = json
                self.list = list
                self.repository = repository
                self.inventory = inventory
            }
        }
    }

    extension Fleet.Application.Standard {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "standard",
                abstract: "Say which clauses of its standard the package shows with code and a test, and which it leaves out.",
                discussion: """
                    Run it in a package directory (rule-codes/Issues#303). A package asks for it by naming a clause in a \
                    test; where no test names one, nothing is judged. A test names its clauses with tags of Swift Testing, \
                    declared once in its test target, so that the compiler refuses one that is misspelled:

                    extension Tag {
                        @Tag static var `section 2`: Self
                        @Tag static var `rule field`: Self
                    }

                    @Test(.tags(.`section 2`, .`rule field`)) func `a field may be quoted`() { … }

                    A clause is written section 2.1, section A for an appendix, or rule and a name of the grammar as the \
                    document writes it. A tag on a suite counts for each of its tests, and a tag of another form is no clause. \
                    What the package leaves out, and why, is stated in rule.codes' inventory with the signed-in tool \
                    census_state, under excludes: what (the clauses), reason (obsolete, another package, advice or not done \
                    yet) and detail (why, the package, or the open issue as owner/name#number).

                    A package may also ask for the sentences of an RFC that say MUST, SHOULD or REQUIRED: it names one, \
                    and from then on each of them is a clause beside the sections and rules. A sentence is named as \
                    sentence, its section and the first eight digits of the SHA-256 of its words, such as \
                    sentence 4.2-1a2b3c4d; --list gives the names.

                    The document is the RFC the repository is named after. Its clauses are read from its text at \
                    rfc-editor.org: every numbered section and appendix with text of its own, and every rule of its grammar. \
                    References, thanks and addresses are not counted.

                    Until rule-codes/Issues#407 is closed, the file \(Fleet::Fleet.Standard.file) is read in place of tags and \
                    inventory where it stands. It names the document, for one that is no RFC a \"list\" of its clauses, under \
                    \"shown\" the clauses with their code and tests by name, and under \"left out\" those with their reason.

                    It builds the tests with coverage and runs the tests of each clause alone. A clause is shown when each of \
                    its tests passed and they ran public code of the package. It cannot say that a test checks what the clause asks: that is read by a person. \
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
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "The repository the package is, as rule.codes names it (default: the one of the package's name).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Option(
                    \.build,
                    name: .long(.literal("build")),
                    placeholder: "directory",
                    help: .init(abstract: "The build directory (default: .build).")
                )
                Command::Command.Flag(
                    \.list,
                    name: .long(.literal("list")),
                    help: .init(abstract: "Print every clause the document can hold, sentences too, and judge nothing.")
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
            if list { return try await listed() }
            let file = try Fleet.Application.Compose.path(Fleet::Fleet.Standard.file)
            let trial: Trial
            let standard: Fleet::Fleet.Standard
            if File.System.Stat.exists(at: file) {
                standard = try Fleet::Fleet.Standard(parsing: Fleet.Application.Rename.text(at: file))
                trial = try await Trial.built(in: build)
            } else if try Self.isTagged(in: ".") {
                let row = try await row()
                guard let document = Fleet::Fleet.Standard.document(of: row.repository.name) else {
                    throw .configuration("the tests name clauses, and \(row.repository) is named after no RFC, whose text would give them")
                }
                trial = try await Trial.built(in: build)
                standard = .init(document: document, tests: trial.tagged, excludes: row.excludes)
            } else {
                print(json ? JSON.object([("state", .string("not asked"))]).serialize() : "not asked: no test names a clause")
                return 0
            }
            let verdict = Fleet::Fleet.Standard.Verdict(standard, text: try await document(standard), evidence: try await trial.evidence(for: standard))
            for line in Self.lines(verdict, document: standard.document, json: json) { print(line) }
            return verdict.isGreen ? 0 : 1
        }

        private func listed() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let file = try Fleet.Application.Compose.path(Fleet::Fleet.Standard.file)
            let standard: Fleet::Fleet.Standard
            if File.System.Stat.exists(at: file) {
                standard = try Fleet::Fleet.Standard(parsing: Fleet.Application.Rename.text(at: file))
            } else {
                let name = try await row().repository.name
                guard let document = Fleet::Fleet.Standard.document(of: name) else {
                    throw .configuration("\(name) is named after no RFC, whose text would give the clauses")
                }
                standard = .init(document: document)
            }
            let text = try await document(standard)
            let clauses = standard.clauses(in: text)
            let sentences = standard.asksSentences ? [] : text.map { Fleet::Fleet.Standard.Text($0).sentences } ?? []
            for line in Self.lines(clauses + sentences, document: standard.document, json: json) { print(line) }
            return 0
        }

        package static func lines(_ clauses: [Fleet::Fleet.Standard.Clause], document: Swift.String, json: Swift.Bool) -> [Swift.String] {
            var sections = Cardinal.zero
            var rules = Cardinal.zero
            var sentences = Cardinal.zero
            for clause in clauses {
                switch clause.id {
                case .section: sections = sections.add.saturating(.one)
                case .rule: rules = rules.add.saturating(.one)
                case .sentence: sentences = sentences.add.saturating(.one)
                }
            }
            guard json else {
                return clauses.map { "\($0.id): \($0.title)" } + ["\(document) has \(sections) sections, \(rules) rules and \(sentences) sentences"]
            }
            return clauses.map { JSON.object([("clause", .string($0.id.description)), ("says", .string($0.title))]).serialize() } + [
                JSON.object([
                    ("document", .string(document)), ("sections", .number(Swift.Int(clamping: sections.underlying))),
                    ("rules", .number(Swift.Int(clamping: rules.underlying))), ("sentences", .number(Swift.Int(clamping: sentences.underlying))),
                ]).serialize()
            ]
        }

        static func isTagged(in root: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            let tests = "\(root)/Tests"
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(tests)) else { return false }
            for file in try Fleet.Application.Allocations.swiftFiles(under: tests)
            where Fleet::Fleet.Standard.isTagged(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))) {
                return true
            }
            return false
        }

        private func row() async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Inventory.Row {
            let rows = try await Fleet::Fleet.Inventory.obtain(inventory)
            var name = repository
            if name.isEmpty {
                let package = Fleet::Fleet.Counted.Manifest(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("Package.swift"))).name ?? ""
                let holders = rows.holders(of: package).filter { $0.owner.description != Fleet.forks }
                guard let only = holders.first, holders.count == 1 else {
                    throw .configuration("the inventory holds \(holders.count) repositories named \"\(package)\": give --repository owner/name")
                }
                name = only.description
            }
            guard let slug = Fleet.Repository.Slug(name) else { throw .configuration("give --repository owner/name") }
            guard let row = rows[name] else { throw .configuration(Fleet.Application.Readme.unlisted(slug, in: inventory)) }
            return row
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
