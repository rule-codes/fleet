#if Command
    package import Command
    import Console
    import Diagnostic
    import Environment
    import File_System
    import Git
    import Git_Client
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Compare
    import Fleet_Fork
    import Fleet_Repository_Policy
    import Fleet_Source
    import Fleet_Source_Policy
    import Fleet_Source_Workspace
    import Lint_Check
    import Lint_Check_Report
    import Thread

    extension Fleet.Application {
        @Memberwise
        package struct Lint: Sendable, Command::Command.`Protocol` {
            package var fix: Swift.Bool = false
            package var changed: Swift.Bool = false
            package var rule: Swift.String = ""
            package var report: Swift.String = ""
            package var rules: Swift.Bool = false
            package var kind: Swift.String = ""
            package var inventory: Swift.String = ""
            package var roles: Swift.String = ""
            package var `class`: Swift.String = ""
        }
    }

    extension Fleet.Application.Lint {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "lint",
                abstract: "Lint the package in the current directory as Quality · source does.",
                discussion: """
                    Run it in a package directory of a Git checkout. It lints the working tree and leaves out \
                    every package nested in the folder: a product's root and each leaf get a run of their own. \
                    Of a package nested under Sources or Tests it leaves out only the manifest and the files of its targets. \
                    Each finding is one line: \
                    location, severity, rule and message; errors come last, then every rule over \
                    the repository's limit, then the outcome. The exit status is the one a strict \
                    CI run would give: 0 when Quality · source would pass, 1 when it would fail \
                    (an error, or a rule over its limit), 2 when the lint could not be completed: UNMEASURED, never \
                    clean. The message of every commit that is not yet on the remote is read too, merges aside: a first \
                    line over 72 characters, a second line that is not empty, or a body over five lines is an error. \
                    A rule's limit is its number of findings at the first parent of HEAD. A repository's own CI \
                    does not lint: a public repository's lint of record is the sweep's, a private one's a local run at \
                    the pushed head. \
                    --fix first applies the repairs the linter's rules propose (a rewrite, a new file, \
                    a rename), round after round until none is left, then SwiftLint's own corrections, \
                    then what swift-format can repair (spacing, indentation, import order). A repair \
                    that clears no finding is taken back; what no repair decides is still reported. \
                    A repair that rewrites whole test files runs only when --rule names its rule; --fix alone never \
                    runs it. With --rule, only the repairs of the named rules run, then swift-format's: \
                    --fix --rule "suite per file, test run trait". \
                    --fix changes no file in a folder named Generated, which a generator writes; a finding there is still \
                    reported. It takes away no import that repeats one of another branch of an #if. \
                    --report also writes the JSON report CI keeps as quality-report. \
                    --rules lints nothing: it prints every rule of the package's bundle, as the pinned \
                    swift-linter states it, with the rule's id, its statement in one sentence and one \
                    example of code that passes. Read it before you write. --kind keeps the rules that \
                    give findings in that kind of file: manifest, source or test. A rule whose check is wanted and does \
                    not exist yet is printed with the issue that asks for the check, and counted as giving no findings. \
                    The rules follow the class of the repository that origin names, as its row in rule.codes' \
                    inventory states it (a library's atom or composition as census computed it); the inventory is fetched from rule.codes, or read from --inventory. When \
                    the inventory does not hold origin's owner/name, such as after a move to another organization, \
                    the repository of that name in the inventory is linted, and a line names it. A \
                    repository the inventory does not hold, such as a private product, is linted as not public, \
                    under the class --class gives; without --class, under the rule bundle, and a line says so. \
                    --class gives a class of a repository that is no library, from the signed-in tool census_placement: \
                    a library's class is atom or composition as census computed it, or the class census states, and \
                    is never taken from the caller. --class is needed for a private product: the rule bundle has no \
                    SQL rules, so without --class product its SQL findings do not show. A library census has computed \
                    no class for is linted under no class, and a line says so. Without network and without --inventory \
                    the lint is UNMEASURED. \
                    A file that a rule cannot read, such as a manifest of an unusual shape, is not a stop: it is an \
                    error finding of that rule at the file, and its message names the cause. \
                    In a fork, a line before the outcome measures the fork's own code: its declarations under \
                    `Sources` that are not a typealias, a re-export or a one-call forwarder, and their lines, as \
                    `rule codes fork own` counts them. It is a measure, not a finding, and changes no exit status. \
                    SwiftLint's syntactic_sugar is not counted on a type written with the selector of a module other than \
                    Swift, such as `Array::Array<Int>`: the shorthand would name another type. \
                    SwiftLint's inclusive_language is not counted in a file under a folder named Generated: its words are a \
                    vendor's. \
                    In a fork a finding is not counted when only the upstream's public API causes it: it sits on the \
                    parameters, types, generics, conformances or deprecated old name of a public declaration that the \
                    upstream has too at the baseline the inventory states, on a public import that the upstream's target \
                    has too, on any import of a Foundation module that the upstream's target has too, it is on the name of a \
                    file that the upstream has at the same path, on an existential parameter that the upstream declares with \
                    the same protocol, with or without `any`, on an override that only calls super and that the upstream \
                    declares, or on the spelling of `Void` or a shorthand type in the upstream's public declaration, it is a \
                    `Task.yield` in the body of a public function of that kind whose name says that it yields, or it is \
                    an empty target that the upstream has. A file is left out whole, and --fix never changes it, when the \
                    README names it or its folder under `## What is kept from …` as "- `Sources/Name`: reason" and it is \
                    byte for byte the upstream's at that baseline. So is each file of a test target of the upstream that is \
                    byte for byte the upstream's there; a test file that the fork changed or added is linted. There --fix takes no file of the upstream away and neither \
                    removes nor changes a public declaration of the upstream; a repair that would is not applied, and a line \
                    names it. \
                    For each function, initializer and computed property with a body of \(Fleet::Fleet.Compare.Declaration.lines) lines \
                    or more that the working tree adds under Sources against where the branch left origin/main, the \
                    packages this package takes are asked, through census's public reading of declarations, for the words \
                    of its name; a name of one word is not asked about. A note "compare with" names at most \(Fleet::Fleet.Compare.Candidates.each) candidates of a \
                    declaration and \(Fleet::Fleet.Compare.Candidates.push) of a push and asks whether one call to one would \
                    leave nothing of the body. It is no finding and changes no exit status. When census does not answer, \
                    or holds an older interface of a package than the one taken, a line says so. \
                    With --changed, a README.md at the root of a repository whose README the sweep writes (by rule.codes' \
                    inventory: a public, unarchived repository of \(Fleet.organization), \(Fleet.interfaces), \(Fleet.products) or, with an \
                    original stated, \(Fleet.forks), and no .github) is an error when it differs from origin/main, and --fix \
                    puts back the file of origin/main, or removes it where origin/main has none. A `## Start` section is a \
                    person's and may change. In a fork only what the generator writes is compared: the title, the opening \
                    paragraphs it writes, the licence section and the items under `## What differs from …`; all else, such \
                    as a paragraph of one's own in the opening or beside those items, is a person's and may change. Any other README \
                    that origin/main holds with a person's text elsewhere is not judged. \
                    With --changed, a function, initializer or computed property that the change adds under Sources, \
                    with a body of \(Fleet::Fleet.Compare.Declaration.Body.floor) tokens or more, is an error when a fleet \
                    package this one takes declares a public one with the same name, signature and body, names bound \
                    inside set aside. It is no error when a protocol of the type asks for the member, when the two are \
                    compiled for different platforms, or when they are instance members of types of different names. \
                    With --changed, the hand-written allocation counts under Tests/Allocations are compiled when the change \
                    touches them or a target they use, against the build that `swift build` left in .build. An error that \
                    origin/main does not have is an error; one it has too is a note, and so is a build that is missing or \
                    older than the change. The public types that a changed file declares are asked what `rule codes \
                    conformances` asks. A finding that origin/main does not have is an error, and one it has too is a \
                    note, and so is a question that takes longer than two minutes. Whether the counts still hold, and coverage, are not checked here: a count takes minutes for \
                    the smallest package, and coverage runs every test again. `rule codes allocations --count` and `rule \
                    codes coverage` check them, and the sweep does.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Flag(
                    \.fix,
                    name: .long(.literal("fix")),
                    help: .init(abstract: "Repair what can be repaired before reporting.")
                )
                Command::Command.Flag(
                    \.changed,
                    name: .long(.literal("changed")),
                    help: .init(
                        abstract: "Lint only the Swift files that differ from where the branch left origin/main (committed, "
                            + "staged, unstaged and new) and the manifests, with the facts of the whole package; --report measures all."
                    )
                )
                Command::Command.Option(
                    \.rule,
                    name: .long(.literal("rule")),
                    placeholder: "rules",
                    help: .init(abstract: "With --fix, run only the repairs of these rules, separated by commas.")
                )
                Command::Command.Option(
                    \.report,
                    name: .long(.literal("report")),
                    placeholder: "file",
                    help: .init(abstract: "Also write the JSON report to this file.")
                )
                Command::Command.Flag(
                    \.rules,
                    name: .long(.literal("rules")),
                    help: .init(abstract: "Print the rules, each with one example that passes, and lint nothing.")
                )
                Command::Command.Option(
                    \.kind,
                    name: .long(.literal("kind")),
                    placeholder: "manifest|source|test",
                    help: .init(abstract: "With --rules, only the rules for this kind of file.")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "file",
                    help: .init(abstract: Fleet::Fleet.Inventory.help)
                )
                Command::Command.Option(
                    \.roles,
                    name: .long(.literal("roles")),
                    placeholder: "file",
                    help: .init(abstract: Fleet::Fleet.Roles.help)
                )
                Command::Command.Option(
                    \.class,
                    name: .long(.literal("class")),
                    placeholder: "class",
                    help: .init(abstract: "The class of a repository that is no library and that rule.codes' inventory does not hold.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                let git = Git.Client()
                let stale = Self.stale(
                    built: Fleet.Application.Version.built,
                    executable: try Fleet::Fleet.Source.Application.Executable.path(),
                    git: git
                )
                code = try await outcome(stale: stale, git: git) { print($0) }
            } catch {
                Console.Output.error("rule codes lint: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        static func standing(
            of repository: Swift.String,
            in inventory: Fleet::Fleet.Inventory,
            roles: Fleet::Fleet.Roles = .init(),
            stated: Swift.String
        ) -> (standing: Fleet::Fleet.Repository.Standing, line: Swift.String?) {
            let row = inventory[repository]
            let standing = Fleet::Fleet.Repository.Standing(row, stated: stated, roles: roles, in: inventory)
                .with(title: Fleet::Fleet.Repository.Slug(repository)?.title(in: Fleet.interfaces), publication: Fleet::Fleet.Repository.Slug(repository)?.publication(in: Fleet.interfaces))
            if let row {
                guard row.kind == nil else { return (standing, nil) }
                return (
                    standing,
                    "rule codes lint: census has computed no class for \(repository), so the rules of a class did not run"
                )
            }
            guard stated.isEmpty else { return (standing, nil) }
            return (
                standing,
                "rule codes lint: \(repository) is not in rule.codes' public inventory, so it lints under the rule bundle "
                    + "and no rule of a library's class runs; a repository that is no library takes --class <class>, "
                    + "from the signed-in tool census_placement"
            )
        }

        static func refuse(library stated: Swift.String) throws(Fleet::Fleet.Error) {
            guard Fleet::Fleet.Kind.library(stated) else { return }
            throw .configuration(
                "--class \(stated) is a library's class, which census computes or states: it is never taken from the caller"
            )
        }

        func outcome(
            in directory: Swift.String = ".",
            stale: Swift.String? = nil,
            git: Git.Client = .init(),
            by steps: Steps = .pinned,
            saying say: (Swift.String) -> Swift.Void
        ) async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            if let stale { say(stale) }
            try Self.refuse(library: self.class)
            let selected = try Self.selection(rules: rules, kind: kind, fix: fix, report: report)
            let named = try Self.named(rule, fix: fix, rules: rules)
            let root = try Self.root(at: directory)
            let (origin, revision, before) = try Self.state(of: root, git: git)
            let messages = rules ? [] : Message.unpushed(at: root, git: git)
            var only: Swift.Set<Git.Path>?
            var readme = Readme()
            if changed {
                let comparison = try Comparison(at: root, git: git)
                let inventory = self.inventory
                readme = try await Readme.measure(at: root, origin: origin, base: comparison.base, fix: fix, git: git) {
                    () async throws(Fleet::Fleet.Error) in try await Fleet::Fleet.Inventory.obtain(inventory)
                }
                if comparison.files.isEmpty {
                    let counted = comparison.removed ? await Counted.measure(at: root, git: git) : Counted()
                    for line in readme.said + counted.notes + messages + counted.failing + readme.failing { say(line) }
                    say(
                        comparison.empty(
                            subject: "\(origin)@\(revision.prefix(12))",
                            messages: messages.count,
                            counts: counted.failing.count,
                            readmes: readme.failing.count
                        )
                    )
                    return messages.isEmpty && counted.failing.isEmpty && readme.failing.isEmpty ? 0 : 1
                }
                only = Swift.Set(comparison.files.compactMap(Git.Path.init(rawValue:)))
            }
            let setting = try Setting(
                at: root,
                origin: origin,
                revision: revision,
                inventory: try await Fleet::Fleet.Inventory.obtain(inventory),
                roles: try await Fleet::Fleet.Roles.obtain(roles),
                stated: self.class,
                git: git
            )
            for note in setting.notes { say(note) }
            if rules {
                let listed = try await steps.rules(setting)(selected.map { [$0] } ?? [], false)
                say(listed.hasSuffix("\n") ? Swift.String(listed.dropLast()) : listed)
                say("rule codes lint: \(setting.repository): the rules above are what Quality · source lints with; nothing was linted")
                return 0
            }
            var prepared = try await steps.prepare(setting)()
            var lines: [Swift.String] = []
            if fix {
                let fixed = try await self.fixed(prepared, in: setting, only: only, rules: named, before: before, git: git, by: steps)
                (prepared, only) = (fixed.prepared, fixed.only)
                lines += fixed.lines
            }
            let measured = try await steps.measure(setting)(prepared, report.isEmpty ? only : nil)
            let bytes = try Fleet::Fleet.Error.configuring("the source report is not written as JSON") { () throws(JSON.Error) in
                try Swift.type(of: measured).serialize(measured).serialize(keys: .sorted)
            }
            let parsed = try Self.parsed(bytes)
            if !report.isEmpty { try Fleet.Application.Compose.write(bytes + "\n", at: report) }
            let status = Lint_Place::Lint.Check.Report.Status(parsed, expected: parsed.commitment)
            var ratchet: (failing: [Swift.String], notes: [Swift.String], unread: Swift.Bool) = ([], [], false)
            if !changed, status != .unmeasured {
                let keeping = before.isEmpty && !fix
                ratchet = await Self.ratchet { () async throws(Fleet::Fleet.Error) in try await steps.compare(setting)(parsed, prepared, keeping) }
            }
            let lower = await Lower.measure(at: root, git: git, fetch: Lower.read)
            let counted = changed ? await Counted.measure(at: root, git: git) : Counted()
            let conformed = changed ? await Conformed.measure(at: root, git: git, asking: steps.conformances) : Conformed()
            let copies = changed ? Lower.copies(at: root, git: git) : Lower.Copies()
            lines += ratchet.notes + lower.said + copies.said + counted.notes + conformed.notes + readme.said
            let faults = messages + copies.failing + counted.failing + conformed.failing + readme.failing
            let code = Self.code(
                Fleet::Fleet.CI.Command.Source.Policy.strict.code(
                    status: status,
                    errors: Self.errors(in: parsed, root: "\(root)", only: only) || !ratchet.failing.isEmpty || !faults.isEmpty
                ),
                unread: ratchet.unread
            )
            let subject = "\(setting.repository)@\(revision.prefix(12))"
            let outcome = Self.lines(
                parsed,
                root: "\(root)",
                only: only,
                overruns: ratchet.failing,
                messages: faults,
                compared: lower.notes,
                subject: subject + (!before.isEmpty || fix ? ", working tree" : "") + (changed ? ", changed files" : ""),
                exitCode: code
            )
            lines += outcome.dropLast()
            if setting.standing.fork { lines.append(Self.own(of: "\(root)", subject: subject)) }
            for line in lines + outcome.suffix(1) { say(line) }
            return code
        }

        static func root(at directory: Swift.String) throws(Fleet::Fleet.Error) -> File.Path {
            let root = try Fleet.Application.Compose.canonical(Fleet.Application.Compose.path(directory))
            guard File.Directory(root)[file: File.Path.Component(unchecked: "Package.swift")].stat.isFile else {
                throw .configuration("run it in a package directory; \(root) has no Package.swift")
            }
            return root
        }

        static func state(
            of root: File.Path,
            git: Git.Client
        ) throws(Fleet::Fleet.Error) -> (origin: Fleet::Fleet.Repository.Slug, revision: Swift.String, entries: [Git.Status.Entry]) {
            let (remote, revision, entries) = try Self.read(root) { () throws(Git.Client.Error) in
                (try git.remote("origin", at: root), try git.head(at: root).description, try git.status(at: root))
            }
            return (try Fleet::Fleet.Repository.origin(remote), revision, entries)
        }

        static func read<Value>(
            _ root: File.Path,
            _ body: () throws(Git.Client.Error) -> Value
        ) throws(Fleet::Fleet.Error) -> Value {
            try Fleet::Fleet.Error.naming("cannot read the Git checkout at \(root)", as: Fleet::Fleet.Error.repository, trying: body)
        }

        private func fixed(
            _ given: Setting.Prepared,
            in setting: Setting,
            only: Swift.Set<Git.Path>?,
            rules: Swift.Set<Swift.String>,
            before: [Git.Status.Entry],
            git: Git.Client,
            by steps: Steps
        ) async throws(Fleet::Fleet.Error) -> (prepared: Setting.Prepared, only: Swift.Set<Git.Path>?, lines: [Swift.String]) {
            let root = setting.root
            var (prepared, only) = (given, only)
            let paths = try Self.read(root) { () throws(Git.Client.Error) in try git.paths(at: root) }
            let mended = try await steps.mend(setting)(prepared, paths.compactMap(Git.Path.init(rawValue:)), only, rules)
            var lines = Self.lines(mended)
            only?.formUnion((mended.added + mended.moved.map(\.to)).compactMap(Git.Path.init(rawValue:)))
            let gone = mended.deleted + mended.moved.map(\.from)
            if !gone.isEmpty {
                try await setting.application.unlist(gone.compactMap(Git.Path.init(rawValue:)), root: "\(root)", git: git.executable)
                lines.append(
                    "rule codes lint: the repair moved or removed \(gone.count) files and took their old paths out "
                        + "of Git's index; `git status` shows them"
                )
            }
            if mended.changed { prepared = try await steps.prepare(setting)() }
            let repaired = try await steps.repair(setting)(prepared, only)
            lines += Self.lines(repaired)
            if repaired.changed { prepared = try await steps.prepare(setting)() }
            if changed {
                lines += try Self.read(root) { () throws(Git.Client.Error) in
                    Comparison.pending(try git.status(at: root), before: before, package: Self.folder(of: "\(root)", in: try git.top(at: root)))
                }
            }
            return (prepared, only, lines)
        }

        static func parsed(_ bytes: Swift.String) throws(Fleet::Fleet.Error) -> Lint_Place::Lint.Check.Report {
            try Fleet::Fleet.Error.naming("source report serialization did not parse", as: Fleet::Fleet.Error.configuration) { () throws(JSON.Error) in
                try .deserialize(JSON.parse(bytes))
            }
        }

        static func ratchet(
            _ compare: () async throws(Fleet::Fleet.Error) -> (failing: [Swift.String], notes: [Swift.String])
        ) async -> (failing: [Swift.String], notes: [Swift.String], unread: Swift.Bool) {
            do throws(Fleet::Fleet.Error) {
                let compared = try await compare()
                return (compared.failing, compared.notes, false)
            } catch {
                guard case .unmeasured = error else { return ([], ["ratchet: nothing was compared: \(error)"], false) }
                return ([], ["ratchet: the baseline could not be read, so nothing was compared: \(error)"], true)
            }
        }

        static func code(_ code: Swift.Int32, unread: Swift.Bool) -> Swift.Int32 {
            unread ? Lint_Place::Lint.Check.Report.Status.unmeasured.code : code
        }

        static func own(of root: Swift.String, subject: Swift.String) -> Swift.String {
            do throws(Fleet::Fleet.Error) {
                let own = Fleet::Fleet.Fork.Own(files: try Fleet.Application.Fork.Own.sources(of: root))
                return own.measure(of: subject)
            } catch {
                return "rule codes lint: \(subject): measure: the fork's own code was not measured: \(error)"
            }
        }

        static func changed(
            _ entries: [Swift.String],
            among paths: [Swift.String],
            package: Swift.String = ""
        ) -> [Swift.String] {
            if entries.contains(where: { $0.hasSuffix("/") && package.hasPrefix($0) }) {
                return paths.filter { $0.hasSuffix(".swift") }
            }
            let local = entries.compactMap { entry in
                entry.hasPrefix(package) ? Swift.String(entry.dropFirst(package.count)) : nil
            }
            let files = Swift.Set(local.filter { !$0.hasSuffix("/") })
            let directories = Swift.Set(local.filter { $0.hasSuffix("/") })
            return paths.filter { path in
                path.hasSuffix(".swift") && (files.contains(path) || directories.contains(where: path.hasPrefix))
            }
        }

        static func folder(of root: Swift.String, in top: Swift.String) -> Swift.String {
            let base = closed(top)
            guard root.hasPrefix(base), root != base else { return "" }
            return closed(Swift.String(root.dropFirst(base.count)))
        }

        static func closed(_ folder: Swift.String) -> Swift.String { folder.hasSuffix("/") ? folder : folder + "/" }

        static func file(of finding: Lint_Place::Lint.Check.Finding, under root: Swift.String) -> Swift.String {
            let file = finding.diagnostic.location.file.path?.string ?? finding.diagnostic.location.file.id
            let prefix = closed(root)
            return file.hasPrefix(prefix) ? Swift.String(file.dropFirst(prefix.count)) : file
        }

        static func errors(
            in report: Lint_Place::Lint.Check.Report,
            root: Swift.String,
            only: Swift.Set<Git.Path>?
        ) -> Swift.Bool {
            guard let only else { return report.errors }
            return report.measurements.contains { measurement in
                guard case .findings(let findings) = measurement.verdict else { return false }
                return findings.contains { finding in
                    finding.diagnostic.severity == .error && Git.Path(rawValue: file(of: finding, under: root)).map(only.contains) == true
                }
            }
                || report.artifacts.contains { evidence in
                    if case .findings = evidence.verdict { only.contains(evidence.artifact.path) } else { false }
                }
                || report.controls.contains { evidence in
                    if case .findings = evidence.verdict { true } else { false }
                }
        }

        static func named(
            _ rule: Swift.String,
            fix: Swift.Bool,
            rules: Swift.Bool
        ) throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            guard !rule.isEmpty else { return [] }
            guard fix, !rules else { throw .configuration("--rule goes with --fix") }
            return Swift.Set(
                rule.split(separator: ",").map { name in
                    Swift.String(name.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
                }
            )
        }

        static func selection(
            rules: Swift.Bool,
            kind: Swift.String,
            fix: Swift.Bool,
            report: Swift.String
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Kind? {
            guard rules else {
                guard kind.isEmpty else { throw .configuration("--kind goes with --rules") }
                return nil
            }
            guard !fix, report.isEmpty else {
                throw .configuration("--rules lints nothing, so it takes neither --fix nor --report")
            }
            guard !kind.isEmpty else { return nil }
            guard let selected = Fleet::Fleet.Source.Kind(rawValue: kind) else {
                let kinds = Fleet::Fleet.Source.Kind.allCases.map { "\($0)" }.joined(separator: ", ")
                throw .configuration("--kind \(kind) is no kind of file; it is one of \(kinds)")
            }
            return selected
        }

        static func lines(_ repaired: Fleet.Source.Repaired) -> [Swift.String] {
            let named = Swift.Set(repaired.repairs.map(\.file.description))
            var lines: [Swift.String] = repaired.repairs.map { repair in
                repair.lines.isEmpty
                    ? "fixed: \(repair.file): \(repair.rule): lines added, none changed"
                    : "fixed: \(repair.file): \(repair.rule): lines \(repair.spans) changed or removed"
            }
            lines += repaired.rewritten.filter { !named.contains($0) }.map { "fixed: \($0)" }
            lines += repaired.added.map { "fixed: \($0) (new file)" }
            lines += repaired.moved.map { "fixed: \($0.from) -> \($0.to)" }
            lines += repaired.deleted.map { "fixed: \($0) (removed, its text is in another file)" }
            lines += repaired.declined.map { "not fixed: \($0.file): \($0.reason)" }
            return lines
        }

        typealias Found = (error: Swift.Bool, file: Swift.String, record: Diagnostic.Record, text: Swift.String)

        static func ordered(_ findings: [Found]) -> [Found] {
            findings.sorted { first, second in
                if first.error != second.error { return second.error }
                if first.file != second.file { return first.file < second.file }
                if first.record != second.record { return first.record < second.record }
                return first.text < second.text
            }
        }

        static func lines(
            _ report: Lint_Place::Lint.Check.Report,
            root: Swift.String,
            only: Swift.Set<Git.Path>? = nil,
            overruns: [Swift.String],
            messages: [Swift.String] = [],
            compared: [Swift.String] = [],
            subject: Swift.String,
            exitCode: Swift.Int32
        ) -> [Swift.String] {
            let status = Lint_Place::Lint.Check.Report.Status(report, expected: report.commitment)
            if case .unmeasured = status {
                let printed = "rule codes ci source:"
                return messages
                    + Fleet::Fleet.CI.Command.Source.summary(report, exitCode: exitCode, limit: .max)
                    .map { $0.hasPrefix(printed) ? "rule codes lint: \(subject):" + $0.dropFirst(printed.count) : $0 }
            }
            var findings: [Found] = []
            for measurement in report.measurements {
                guard case .findings(let found) = measurement.verdict else { continue }
                for finding in found {
                    let diagnostic = finding.diagnostic
                    let file = file(of: finding, under: root)
                    guard only.map({ only in Git.Path(rawValue: file).map(only.contains) == true }) ?? true else { continue }
                    findings.append(
                        (
                            diagnostic.severity == .error,
                            file,
                            diagnostic,
                            "\(file):\(diagnostic.location.line):\(diagnostic.location.column): \(diagnostic.severity): "
                                + "[\(measurement.engine.token) \(finding.rule.token)] \(diagnostic.message)"
                        )
                    )
                }
            }
            var lines = ordered(findings).map(\.text)
            var severities = findings.map(\.record.severity)
            for evidence in report.artifacts {
                guard case .findings(let reasons) = evidence.verdict else { continue }
                guard only?.contains(evidence.artifact.path) ?? true else { continue }
                severities += reasons.map { _ in .error }
                lines += reasons.map { "\(evidence.artifact.path): error: [\(evidence.predicate.token)] \($0.code): \($0.detail)" }
            }
            for evidence in report.controls {
                guard case .findings(let reasons) = evidence.verdict else { continue }
                severities += reasons.map { _ in .error }
                lines += reasons.map { "control \(evidence.identity): error: \($0.code): \($0.detail)" }
            }
            severities += messages.map { _ in .error }
            lines += messages
            severities += compared.map { _ in .note }
            lines += compared
            lines += overruns
            let errors = severities.filter { $0 == .error }.count
            let warnings = severities.filter { $0 == .warning }.count
            let notes = severities.filter { $0 != .error && $0 != .warning }.count
            let outcome =
                switch exitCode {
                case 0: "Quality · source would pass"
                case Lint_Place::Lint.Check.Report.Status.unmeasured.code: "UNMEASURED: Quality · source could not be measured"
                default: "Quality · source would fail"
                }
            if severities.isEmpty && overruns.isEmpty {
                lines.append("rule codes lint: \(subject): clean; \(outcome) (exit \(exitCode))")
            } else {
                lines.append(
                    "rule codes lint: \(subject): \(errors) errors, \(warnings) warnings, \(notes) notes, "
                        + "\(overruns.count) rules over their limit; \(outcome) (exit \(exitCode))"
                )
            }
            return lines
        }
    }

    extension Fleet.Application.Lint {
        static func stale(built: Swift.String, executable: File.Path, git: Git.Client) -> Swift.String? {
            guard let commit = Git.Object.ID(rawValue: built) else { return nil }
            guard let directory = executable.parent else { return nil }
            do throws(Git.Client.Error) {
                guard try git.repository(at: directory), try git.contains(commit: commit, at: directory) else { return nil }
                let head = try git.head("refs/remotes/origin/main", at: directory)
                guard head != commit, try git.ancestor(commit, of: head, at: directory) else { return nil }
                let behind = try git.count(of: "\(commit)..\(head)", at: directory)
                let checkout = try git.top(at: directory)
                let commits = "\(behind)" == "1" ? "1 commit" : "\(behind) commits"
                return "rule codes lint: this rule was built from \("\(commit)".prefix(12)), \(commits) "
                    + "behind origin/main \("\(head)".prefix(12)) of its checkout \(checkout); rebuild it there"
            } catch {
                return nil
            }
        }
    }
#endif
