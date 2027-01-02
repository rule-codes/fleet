#if Command
    internal import Source_Identity
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Conformance
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Product_Macro
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Counted
    import Fleet_Reason

    extension Fleet.Application {
        @Memberwise
        package struct Conformances: Sendable, Command::Command.`Protocol` {
            package var build: Swift.String = ".build"
            package var json: Swift.Bool = false
            package var write: Swift.Bool = false
            package var reasons: Swift.String = ""
            package var repository: Swift.String = ""
            package var state: Swift.Bool = false
            package var files: [Swift.String] = []
        }
    }

    extension Fleet.Application.Conformances {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "conformances",
                abstract: "Say which of Sendable, Equatable and Hashable hold for the package's public value types.",
                discussion: """
                    Run it in a package directory (rule-codes/Issues#134). It reads the package structs and enums of \
                    each library target, an enum without a case left out, and asks the compiler from a scratch package \
                    under <build>/conformances, which names this one by its path, whether each type conforms to \
                    Sendable, Equatable and Hashable, inferred conformances included; each generic parameter is given \
                    Int, one constrained to AnyObject a class that is Sendable and Hashable, one constrained to a \
                    class of the target that class, one constrained to a protocol of the package a public type of its \
                    libraries without a generic parameter that declares it, and one constrained to a standard protocol \
                    that Int does not meet a standard type that does, such as Never for Error. Where no such public type declares the package's protocol, the question is asked again inside a generic function with the same requirements. A question that cannot be asked is not judged, and the package is \
                    then not green, unless the compiler refuses the type because a given type does not meet a \
                    requirement of a generic parameter. A type with a stored weak or unowned property is not asked \
                    Equatable or Hashable: a weak reference turns nil, so its hash would change, and an unowned one traps \
                    once its object is gone. Nor is a type with a deinit: \
                    it is a unique handle, and equality of what it stores does not fit it. Nor is a type that holds a \
                    secret, one whose own code gives a property it stores to CPU.Secret.mark: the equality the compiler \
                    writes stops at the first difference, so its time tells the secret. A type that stores a SwiftSyntax \
                    node, directly or through a type of the package without its own ==, gets no Equatable or Hashable \
                    either: a node is compared by its identity, so two equal sources would be unequal. A scratch copy asks \
                    the compiler which stored types conform to SyntaxProtocol. Each of these two is named as left out, with \
                    the reason, unless the type declares the conformance. A type that stores a type of the platform's C library, \
                    such as pthread_t or siginfo_t, directly or through a type of the package that does not declare the conformance, \
                    gets none of the three: its layout differs per platform, and only one platform's compiler is asked. It is \
                    left out with that reason; which stored names the C library declares is asked of the compiler. A conformance that holds is declared when the type's declaration or an extension in the \
                    target names it (Hashable declares Equatable), and inferred otherwise. For each that does not \
                    hold, a scratch copy of the package adds it, conditional on every generic parameter in scope, at \
                    the end of the file that declares the type, or of the `#if` in that file that holds the \
                    declaration, and is built with every trait and with the default traits: when it builds, the finding is \
                    \"possible and missing\". For each type that writes Sendable without a condition, a second copy \
                    takes that out and the compiler is asked again: when the type is still Sendable, the finding is \
                    \"declared and inferred\", and its place and digest follow. A recorded reason with the claim toolchain \
                    takes that finding away, and --write then leaves the declaration, while an issue the reason names as \
                    owner/name#number or by its URL is open: a compiler fault needs the declaration. A Sendable written under another `#if`, such as a trait's, has a condition \
                    and is not asked: the trait's code may need it. A type under `#if os(...)` or `#if canImport(...)` whose condition does \
                    not hold here is absent and not asked. A conformance that the package marks unavailable is refused on \
                    purpose: it is answered so, and is no finding. A copy is built again as long as a round settles something: a \
                    conformance still open after a round that settles nothing is named as not judged, with the reason. Nothing is written into this package. It prints, per \
                    target, each finding and each conformance that could not be asked, and a last line with the \
                    state: green when there is no finding, red when there is one or a question is not judged, empty when the libraries have no \
                    package struct or enum with a value. --json prints instead one JSON object per type and \
                    conformance (target, type, conformance, state declared, inferred, missing, unavailable, absent or unknown, \
                    frozen, generic, finding, message) and last the package's state with its totals. --write writes each finding into this \
                    package: it takes each declared Sendable the compiler infers out of the declaration and its \
                    extensions, and appends each missing conformance that built in the copy to the file of the type's \
                    declaration, as the copy did. A change is kept only when the package then builds with its default traits and its tests pass with every trait \
                    (it builds, when it has no tests): all changes are tried at once, and when that fails, by halves down \
                    to each conformance, which is left out with the reason. When the package does not pass before the \
                    change, nothing is written. A conformance that could not be asked is left alone. With --file, only \
                    the types that the named files declare are judged; `rule codes lint --changed` asks this of the \
                    files a change touches. It prints each \
                    change, written or not written with its reason; --json gives each finding's line a field written, \
                    and unwritten with the reason. The exit status is 0 when green or empty, 1 when red, and 2 when it \
                    could not run; with --write, red means a finding was not written.

                    \(Fleet.Application.Reasons.help)
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.build,
                    name: .long(.literal("build")),
                    placeholder: "directory",
                    help: .init(abstract: "The build directory (default: .build).")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per type and conformance, and for the package.")
                )
                Command::Command.Flag(
                    \.write,
                    name: .long(.literal("write")),
                    help: .init(abstract: "Write each finding into the package where it then builds and its tests pass.")
                )
                Command::Command.Option(
                    \.reasons,
                    name: .long(.literal("reasons")),
                    placeholder: "file",
                    help: .init(abstract: "\(Fleet.Application.Reasons.options.reasons)")
                )
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "\(Fleet.Application.Reasons.options.repository)")
                )
                Command::Command.Flag(
                    \.state,
                    name: .long(.literal("state")),
                    help: .init(abstract: "\(Fleet.Application.Reasons.options.state)")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.files,
                    name: .long(.literal("file")),
                    placeholder: "file",
                    help: .init(abstract: "Judge only the types this file declares, named from the package's folder. Repeat it.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await checked()
            } catch {
                Console.Output.error("rule codes conformances: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func judges(_ subject: Source::Source.Swift.Conformance.Subject) -> Swift.Bool {
            files.isEmpty || files.contains(subject.file.description)
        }

        private func checked() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let root = try Self.absolute(".")
            let written = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("Package.swift"))
            let manifest = Fleet::Fleet.Counted.Manifest(written)
            guard let package = manifest.name else { throw .configuration("Package.swift names no package") }
            var targets: [Target] = []
            var whole = Source::Source.Swift.Conformance.Reading()
            var syntactic: [File.Path] = []
            let traits = written.contains("trait") ? Swift.Set(try await Self.traits(of: root)) : []
            for file in try Fleet.Application.Allocations.swiftFiles(under: "\(root)/Sources") {
                let path = try Fleet.Application.Compose.path(Fleet.Application.Traps.relative(file, to: root))
                let reading = Source::Source.Swift.Conformance.Reading(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file)), file: path, traits: traits)
                if reading.importsSyntax { syntactic.append(path) }
                whole.merge(reading)
            }
            for library in manifest.libraries {
                var reading = Source::Source.Swift.Conformance.Reading()
                var files: [File.Path] = []
                for file in try Fleet.Application.Allocations.swiftFiles(under: library.path.description) {
                    let path = try Fleet.Application.Compose.path(Fleet.Application.Traps.relative(file, to: root))
                    files.append(path)
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    reading.merge(Source::Source.Swift.Conformance.Reading(text, file: path, traits: traits))
                }
                targets.append(.init(library: library, reading: reading, files: files))
            }
            let libraries = targets.map { (reading: $0.reading, module: $0.module) }
            targets = targets.map { target in
                var reading = target.reading
                reading.borrow(from: whole, libraries: libraries)
                return .init(library: target.library, reading: reading, files: target.files)
            }
            var answers: [Source::Source.Swift.Conformance.Question: Source::Source.Swift.Conformance.Answer] = [:]
            var questions: [Source::Source.Swift.Conformance.Question] = []
            var unasked: [(target: Swift.String, subject: Source::Source.Swift.Conformance.Subject)] = []
            var owners: [Source::Source.Swift.Conformance.Question: Target] = [:]
            for target in targets {
                for subject in target.reading.resolved where judges(subject) {
                    guard let type = target.reading.expression(of: subject, module: target.module) else {
                        unasked.append((target.library.target, subject))
                        continue
                    }
                    for name in Source::Source.Swift.Conformance.Name.allCases where subject.asks(name) {
                        let question = Source::Source.Swift.Conformance.Question(subject: subject, conformance: name, type: type)
                        questions.append(question)
                        owners[question] = target
                    }
                }
            }
            guard !questions.isEmpty || !unasked.isEmpty else {
                if json {
                    print(JSON.object([("package", .string(package)), ("state", .string("empty")), ("types", .number(0))]).serialize())
                } else {
                    print("empty: \(package) has no public struct or enum with a value")
                }
                return 0
            }
            let question = Fleet.Application.Reasons.Question(
                command: "conformances",
                root: root,
                build: build,
                file: reasons,
                repository: repository,
                claims: Fleet::Fleet.Reason.Claim.conformances
            )
            let slug = try await question.named(stating: state)
            let recorded = try await question.own()
            try Fleet.Application.Allocations.create("\(build)/conformances")
            let scratch = try Self.absolute("\(build)/conformances")
            let products = targets.map { "\($0.library.product)" }
            let modules = targets.map(\.module)
            let shared = "\(scratch)/probe/.build"
            let versions = "\(scratch)/probe/\(Fleet.Application.Sweep.Pinned.resolved)"
            var outside = targets.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1.reading.outside) }
            answers = try await Self.ask(questions, dependency: root, products: products, modules: modules, outside: outside, probe: "\(scratch)/probe", scratch: shared)

            var unshaped: Swift.Set<Swift.String> = []
            for question in questions {
                if case .unknown = answers[question], let owner = owners[question] { unshaped.formUnion(owner.reading.unshaped(question.subject)) }
            }
            let beneath = try Self.readings(declaring: unshaped, under: "\(shared)/checkouts")
            let generic = questions.compactMap { question -> (Source::Source.Swift.Conformance.Question, Source::Source.Swift.Conformance.Question)? in
                guard let answer = answers[question], case .unknown(let why) = answer, let owner = owners[question] else { return nil }
                if let again = owner.reading.selected(question, module: owner.module, after: answer) { return (question, again) }
                var reading = owner.reading
                reading.borrow(Swift.Set(reading.unshaped(question.subject)), beneath: beneath)
                guard let again = reading.generic(question, module: owner.module, after: why)
                else { return nil }
                return (question, again)
            }
            if !generic.isEmpty {
                for (question, _) in generic { outside.formUnion(owners[question]?.reading.modules[question.subject.file] ?? []) }
                let again = try await Self.asked(
                    generic.map(\.1),
                    dependency: root,
                    products: products,
                    modules: modules,
                    outside: outside,
                    probe: "\(scratch)/probe",
                    scratch: shared
                )
                for (question, replacement) in generic {
                    guard let answer = again.answers[replacement], answer.spelled != "unknown",
                        let index = questions.firstIndex(of: question)
                    else { continue }
                    questions[index] = replacement
                    answers[replacement] = answer
                    owners[replacement] = owners[question]
                }
            }

            let traited = !traits.isEmpty
            var left: [Source::Source.Swift.Conformance.Question: Swift.String] = [:]
            var missing = questions.filter { answers[$0] == .missing }
            var possible: Swift.Set<Source::Source.Swift.Conformance.Question> = []
            var impossible: [Source::Source.Swift.Conformance.Question: Swift.String] = [:]
            var added: [Source::Source.Swift.Conformance.Question: Source::Source.Swift.Conformance.Addition] = [:]
            var unsettled: [Source::Source.Swift.Conformance.Question: Swift.String] = [:]
            for question in missing where question.subject.declares(question.conformance) {
                left[question] =
                    "it declares \(question.conformance.spelled) under a condition that the given types do not meet, "
                    + "and the compiler ignores a second conformance"
            }
            missing.removeAll { left[$0] != nil }
            if !missing.isEmpty {
                let copy = "\(scratch)/added-\(package)"
                try await Self.copy(root, to: copy, build: build)
                try Self.pin(copy, by: versions)
                let settling = try await Settling(copy: copy, probe: "\(scratch)/probe-added", scratch: shared, versions: versions, products: products)
                var held: [Source::Source.Swift.Conformance.Question: [(holding: Source::Source.Swift.Conformance.Holding, name: Swift.String)]] = [:]
                for question in missing { held[question] = whole.held(of: question.subject, for: question.conformance) }
                let foreign = try await settling.declared(Swift.Set(held.values.flatMap { $0.map(\.name) }))
                for question in missing {
                    guard let found = held[question]?.first(where: { foreign.contains($0.name) }) else { continue }
                    left[question] = "\(found.holding.owner) stores \(found.holding.type): \(Source::Source.Swift.Conformance.Foreign.marker)"
                }
                missing.removeAll { left[$0] != nil }
                if !syntactic.isEmpty, missing.contains(where: { $0.conformance != .sendable }) {
                    let nodes = try await Nodes(settling: settling, files: syntactic).found()
                    for question in missing where question.conformance != .sendable {
                        guard let holding = whole.node(of: question.subject, among: nodes) else { continue }
                        left[question] = "\(holding.owner) stores \(holding.type): \(Source::Source.Swift.Conformance.Holding.marker), so two equal sources would be unequal"
                    }
                    missing.removeAll { left[$0] != nil }
                }
                let additions = missing.compactMap { question -> (Source::Source.Swift.Conformance.Question, Source::Source.Swift.Conformance.Addition)? in
                    owners[question]?.reading.parameters(of: question.subject).map {
                        (question, .init(subject: question.subject, conformance: question.conformance, parameters: $0))
                    }
                }
                let failed = try await Self.add(additions.map(\.1), to: settling, traited: traited)
                for (question, addition) in additions {
                    if let message = failed.unsettled[addition] {
                        unsettled[question] = message
                    } else if let message = failed.refused[addition] {
                        impossible[question] = message
                    } else {
                        possible.insert(question)
                    }
                    added[question] = addition
                }
            }

            let candidates = questions.filter { $0.conformance == .sendable && $0.subject.sendableWritten && answers[$0] == .holds }
            var inferred: Swift.Set<Source::Source.Swift.Conformance.Question> = []
            if !candidates.isEmpty {
                let copy = "\(scratch)/removed-\(package)"
                try await Self.copy(root, to: copy, build: build)
                try Self.pin(copy, by: versions)
                let removal = try await Self.removed(
                    candidates,
                    copy: copy,
                    files: targets.flatMap(\.files),
                    products: products,
                    modules: modules,
                    outside: outside,
                    probe: "\(scratch)/probe-removed",
                    scratch: shared,
                    versions: versions,
                    isolated: written.contains("defaultIsolation") || written.contains("default-isolation")
                )
                inferred = removal.inferred
                for (question, message) in removal.unsettled { unsettled[question] = message }
            }

            let judged = Fleet::Fleet.Reason.Judged(recorded, at: Swift.Set(candidates.map(\.subject.identity)))
            var told: [Source::Source.Swift.Conformance.Question: Swift.String] = [:]
            var reasoned: Swift.Set<Source::Source.Swift.Conformance.Question> = []
            for question in inferred {
                told[question] = judged.said(at: question.subject.identity)
                guard let reason = judged.reason(at: question.subject.identity) else { continue }
                if let fault = await Fleet.Application.Reasons.fault(in: reason) { told[question] = fault } else { reasoned.insert(question) }
            }
            inferred.subtract(reasoned)
            if state, let slug {
                let bare = questions.filter(inferred.contains).map(\.subject.identity).filter { judged.reason(at: $0) == nil }
                for row in Fleet.Application.Reasons.rows(bare, report: "conformance", of: slug) { print(row) }
                return 0
            }

            var unwritten: [Source::Source.Swift.Conformance.Question: Swift.String] = [:]
            if write {
                let changes: [(question: Source::Source.Swift.Conformance.Question, change: Source::Source.Swift.Conformance.Change)] =
                    questions.filter(inferred.contains).map { ($0, .removal($0)) }
                    + questions.filter(possible.contains).compactMap { question in added[question].map { (question, .addition($0)) } }
                if !changes.isEmpty {
                    let refused = try await Self.written(changes.map(\.change), root: root, files: targets.flatMap(\.files), traited: traited)
                    for (question, change) in changes {
                        if let why = refused[change] { unwritten[question] = why }
                        if !json {
                            let state = refused[change] == nil ? "written" : "not written"
                            let why = refused[change].map { "\t\($0)" } ?? ""
                            print("\(state)\t\(change.spelled)\t\(change.subject.name)\t\(change.conformance.spelled)\(why)")
                        }
                    }
                }
            }

            var findings = 0
            var unjudged = 0
            var unknown = 0
            var absent = 0
            var withheld = left.count
            for target in targets {
                let own = questions.filter { owners[$0]?.library.target == target.library.target }
                var lines: [Swift.String] = []
                for (question, answer) in own.compactMap({ question in answers[question].map { (question, $0) } }) {
                    var state = answer.spelled
                    var message: Swift.String?
                    var finding: Swift.String?
                    switch answer {
                    case .holds:
                        state = question.subject.declares(question.conformance) ? "declared" : "inferred"
                        if inferred.contains(question) { finding = Fleet.Application.Lint.Conformed.Finding.excusable }

                    case .missing:
                        if possible.contains(question) { finding = "possible and missing" }
                        if left[question] != nil { state = "left out" }
                        message = left[question] ?? impossible[question]

                    case .unavailable: break

                    case .absent:
                        absent += 1

                    case .unknown(let why):
                        unknown += 1
                        message = why
                    }
                    if finding != nil { findings += 1 }
                    if let why = unsettled[question] { message = why }
                    let blind =
                        unsettled[question] != nil || answer.broken(given: target.reading.conformers.map(\.type))
                        || (answer.spelled == "unknown" && target.reading.classed(question.subject))
                    if blind { unjudged += 1 }
                    if json {
                        var fields: [(Swift.String, JSON)] = [
                            ("target", .string(target.library.target)), ("type", .string(question.subject.name)),
                            ("conformance", .string(question.conformance.spelled)), ("state", .string(state)),
                            ("frozen", .bool(question.subject.frozen)), ("generic", .bool(question.subject.parameters != [])),
                        ]
                        if let finding { fields.append(("finding", .string(finding))) }
                        if write, finding != nil {
                            fields.append(("written", .bool(unwritten[question] == nil)))
                            if let why = unwritten[question] { fields.append(("unwritten", .string(why))) }
                        }
                        if let told = told[question] {
                            fields += [
                                ("place", .string(question.subject.identity.name)), ("digest", .string(question.subject.identity.digest.description)),
                                ("reason", .string(told)),
                            ]
                        }
                        if let message { fields.append(("message", .string(message))) }
                        print(JSON.object(fields).serialize())
                    } else if let finding {
                        let place = told[question].map { "\t\(question.subject.identity.name)\t\(question.subject.identity.digest)\t\($0)" } ?? ""
                        lines.append("    \(finding)\t\(question.subject.name)\t\(question.conformance.spelled)\(place)")
                    } else if let why = unsettled[question] {
                        lines.append("    not judged\t\(question.subject.name)\t\(question.conformance.spelled)\t\(why)")
                    } else if let why = left[question] {
                        lines.append("    left out\t\(question.subject.name)\t\(question.conformance.spelled)\t\(why)")
                    } else if reasoned.contains(question), let why = told[question] {
                        lines.append("    declared with a reason\t\(question.subject.name)\t\(question.conformance.spelled)\t\(why)")
                    } else if case .unknown(let why) = answer {
                        lines.append("    \(blind ? "not judged" : "unknown")\t\(question.subject.name)\t\(question.conformance.spelled)\t\(why)")
                    }
                }
                for entry in unasked where entry.target == target.library.target {
                    unknown += 1
                    let why = "a type on its path has a pack"
                    if json {
                        print(
                            JSON.object([
                                ("target", .string(entry.target)), ("type", .string(entry.subject.name)), ("state", .string("unknown")),
                                ("message", .string(why)),
                            ]).serialize()
                        )
                    } else {
                        lines.append("    unknown\t\(entry.subject.name)\t\(why)")
                    }
                }
                for subject in target.reading.resolved where judges(subject) {
                    guard let secret = subject.secret else { continue }
                    for name in Source::Source.Swift.Conformance.Name.allCases where !subject.asks(name) && !subject.declares(name) {
                        let why = "it holds a secret, \(secret), and the equality the compiler writes stops at the first difference"
                        withheld += 1
                        if json {
                            print(
                                JSON.object([
                                    ("target", .string(target.library.target)), ("type", .string(subject.name)), ("conformance", .string(name.spelled)),
                                    ("state", .string("left out")), ("message", .string(why)),
                                ]).serialize()
                            )
                        } else {
                            lines.append("    left out\t\(subject.name)\t\(name.spelled)\t\(why)")
                        }
                    }
                }
                if !json {
                    let types = Swift.Set(own.map(\.subject.name)).count
                    print("\(target.library.target): \(types) public structs and enums with a value")
                    for line in lines { print(line) }
                }
            }
            let types = Swift.Set(questions.map(\.subject.name)).count + unasked.count
            let remaining = write ? unwritten.count : findings
            let state = remaining > 0 || unjudged > 0 ? "red" : "green"
            let missed = possible.count
            let redundant = inferred.count
            if !judged.counted.isEmpty || !judged.refused.isEmpty { for line in Fleet.Application.Reasons.lines(judged, json: json) { print(line) } }
            if json {
                var fields: [(Swift.String, JSON)] = [
                    ("package", .string(package)), ("state", .string(state)), ("types", .number(types)),
                    ("possible and missing", .number(missed)), ("declared and inferred", .number(redundant)),
                    ("unknown", .number(unknown)), ("not judged", .number(unjudged)), ("absent", .number(absent)),
                    ("left out", .number(withheld)), ("declared with a reason", .number(reasoned.count)),
                ]
                if write { fields += [("written", .number(findings - unwritten.count)), ("unwritten", .number(unwritten.count))] }
                print(JSON.object(fields).serialize())
            } else {
                let written = write ? "; \(findings - unwritten.count) written, \(unwritten.count) not written" : ""
                let asked =
                    "\(unknown) not asked (\(unjudged) not judged), \(absent) absent on this platform, "
                    + "\(withheld) left out, \(reasoned.count) declared with a reason"
                print("\(state): \(types) types; \(missed) possible and missing, \(redundant) declared and inferred, \(asked)\(written)")
            }
            return state == "red" ? 1 : 0
        }
    }

    extension Fleet.Application.Conformances {
        static func asked(
            _ questions: [Source::Source.Swift.Conformance.Question],
            dependency: Swift.String,
            products: [Swift.String],
            modules: [Swift.String],
            outside: Swift.Set<Swift.String>,
            probe: Swift.String,
            scratch: Swift.String,
            versions: Swift.String? = nil
        ) async throws(Fleet::Fleet.Error) -> (answers: [Source::Source.Swift.Conformance.Question: Source::Source.Swift.Conformance.Answer], failure: [Source::Source.Swift.Conformance.Diagnostic]?) {
            let directory = "\(probe)/Sources/ConformanceProbe"
            try Fleet.Application.Allocations.create(directory)
            let mirrors = Fleet.Application.Sweep.Pinned.file
            try Fleet.Application.Allocations.mirror(from: "\(dependency)/\(mirrors)", to: "\(probe)/\(mirrors)")
            try Fleet.Application.Allocations.mirror(
                from: versions ?? "\(dependency)/\(Fleet.Application.Sweep.Pinned.listed)",
                to: "\(probe)/\(Fleet.Application.Sweep.Pinned.resolved)"
            )
            let traits = try await Self.traits(of: dependency)
            try Fleet.Application.Rename.write(Self.manifest(dependency: dependency, products: products, traits: traits), to: Fleet.Application.Compose.path("\(probe)/Package.swift"))
            var answers: [Source::Source.Swift.Conformance.Question: Source::Source.Swift.Conformance.Answer] = [:]
            var remaining = questions
            while true {
                let source = Source::Source.Swift.Conformance.Probe(imports: modules, outside: outside, questions: remaining)
                try Fleet.Application.Rename.write(source.text, to: Fleet.Application.Compose.path("\(directory)/Probe.swift"))
                let build = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", probe, "--scratch-path", scratch])
                let diagnostics = Source::Source.Swift.Conformance.Diagnostic.all(in: build.out + "\n" + build.err)
                var placed: [Source::Source.Swift.Conformance.Question: [Source::Source.Swift.Conformance.Diagnostic]] = [:]
                for diagnostic in diagnostics where diagnostic.file.description.hasSuffix("ConformanceProbe/Probe.swift") {
                    if let question = source.lines[diagnostic.line] { placed[question, default: []].append(diagnostic) }
                }
                var refused = false
                for (question, found) in placed {
                    if let answer = Source::Source.Swift.Conformance.Answer.reading(found, question: question) {
                        answers[question] = answer
                        if answer != .absent { refused = true }
                    }
                }
                remaining.removeAll { answers[$0] != nil }
                if build.code == 0 {
                    for question in remaining { answers[question] = .holds }
                    return (answers, nil)
                }
                guard refused else {
                    let errors = diagnostics.filter(\.error)
                    return (answers, errors.isEmpty ? [.init(file: try Fleet.Application.Compose.path(dependency), line: 0, error: true, message: Self.said(build.err + "\n" + build.out))] : errors)
                }
            }
        }

        static func ask(
            _ questions: [Source::Source.Swift.Conformance.Question],
            dependency: Swift.String,
            products: [Swift.String],
            modules: [Swift.String],
            outside: Swift.Set<Swift.String>,
            probe: Swift.String,
            scratch: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Source::Source.Swift.Conformance.Question: Source::Source.Swift.Conformance.Answer] {
            let result = try await asked(questions, dependency: dependency, products: products, modules: modules, outside: outside, probe: probe, scratch: scratch)
            if let failure = result.failure {
                throw .process(Self.unbuilt(failure, at: dependency))
            }
            return result.answers
        }

        static func readings(
            declaring keys: Swift.Set<Swift.String>,
            under checkouts: Swift.String
        ) throws(Fleet::Fleet.Error) -> [Source::Source.Swift.Conformance.Reading] {
            guard !keys.isEmpty, File(try Fleet.Application.Compose.path(checkouts)).stat.isDirectory else { return [] }
            let names = Swift.Set(keys.compactMap { $0.split(separator: ".").last.map(Swift.String.init) })
            var readings: [Source::Source.Swift.Conformance.Reading] = []
            for file in try Fleet.Application.Allocations.swiftFiles(under: checkouts) where file.contains("/Sources/") {
                let path = try Fleet.Application.Compose.path(file)
                let text = try Fleet.Application.Rename.text(at: path)
                if names.contains(where: text.contains) { readings.append(Source::Source.Swift.Conformance.Reading(text, file: path)) }
            }
            return readings
        }

        static func pin(_ copy: Swift.String, by versions: Swift.String) throws(Fleet::Fleet.Error) {
            guard File(try Fleet.Application.Compose.path(versions)).stat.isFile else { return }
            try Fleet.Application.Allocations.mirror(from: versions, to: "\(copy)/\(Fleet.Application.Sweep.Pinned.resolved)")
        }

        static func add(
            _ additions: [Source::Source.Swift.Conformance.Addition],
            to settling: Settling,
            traited: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> (refused: [Source::Source.Swift.Conformance.Addition: Swift.String], unsettled: [Source::Source.Swift.Conformance.Addition: Swift.String]) {
            let copy = settling.copy
            var originals: [File.Path: Swift.String] = [:]
            for file in Swift.Set(additions.map(\.subject.file)) {
                originals[file] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(copy)/\(file)"))
            }
            var failed: [Source::Source.Swift.Conformance.Addition: Swift.String] = [:]
            var remaining = additions
            while !remaining.isEmpty {
                var placed: [File.Path: [Swift.Int: Source::Source.Swift.Conformance.Addition]] = [:]
                var byFile: [File.Path: [Source::Source.Swift.Conformance.Addition]] = [:]
                var sendables: [Swift.String: [Source::Source.Swift.Conformance.Addition]] = [:]
                for addition in remaining {
                    byFile[addition.subject.file, default: []].append(addition)
                    if addition.conformance == .sendable {
                        sendables["\(addition.subject.file)\u{0}\(addition.subject.simple)", default: []].append(addition)
                    }
                }
                for (file, original) in originals {
                    let written = Source::Source.Swift.Conformance.Addition.appended(byFile[file] ?? [], to: original)
                    placed[file] = written.lines
                    try Fleet.Application.Allocations.put(written.text, at: "\(copy)/\(file)")
                }
                var build = try await settling.built(everyTrait: true)
                if build.code == 0, traited { build = try await settling.built(everyTrait: false) }
                var attributed = false
                var unattributed: [Source::Source.Swift.Conformance.Diagnostic] = []
                for diagnostic in Source::Source.Swift.Conformance.Diagnostic.all(in: build.out + "\n" + build.err) {
                    guard diagnostic.error || diagnostic.sendableSubject != nil else { continue }
                    let file = originals.keys.first { diagnostic.file.description.hasSuffix("/\($0)") }
                    var culprit = file.flatMap { placed[$0]?[diagnostic.line] }
                    if culprit == nil, let file, let name = diagnostic.sendableSubject {
                        culprit = sendables["\(file)\u{0}\(name)"]?.first { failed[$0] == nil }
                    }
                    if let culprit, remaining.contains(culprit) {
                        failed[culprit] = diagnostic.message
                        remaining.removeAll { $0 == culprit }
                        attributed = true
                    } else if diagnostic.error {
                        unattributed.append(diagnostic)
                    }
                }
                if build.code == 0 { return (failed, [:]) }
                if attributed { continue }
                if try await Self.built(settling, originals: originals, adding: [], traited: traited) == nil {
                    let narrowed = try await Source::Source.Swift.Conformance.settled(remaining) { tried async throws(Fleet::Fleet.Error) in
                        try await Self.built(settling, originals: originals, adding: tried, traited: traited)
                    }
                    for (addition, message) in narrowed.refused { failed[addition] = message }
                    return (failed, [:])
                }
                var blamed = false
                for diagnostic in unattributed {
                    guard let file = originals.keys.first(where: { diagnostic.file.description.hasSuffix("/\($0)") }) else { continue }
                    for addition in remaining where addition.subject.file == file {
                        failed[addition] = "the build failed in its file: \(diagnostic.message)"
                        blamed = true
                    }
                    remaining.removeAll { $0.subject.file == file }
                }
                if !blamed {
                    let why = unattributed.first.map { "\($0.file):\($0.line): \($0.message)" } ?? Self.said(build.err + "\n" + build.out)
                    return (failed, remaining.reduce(into: [:]) { $0[$1] = "the copy does not build: \(why)" })
                }
            }
            return (failed, [:])
        }

        static func built(
            _ settling: Settling,
            originals: [File.Path: Swift.String],
            adding additions: [Source::Source.Swift.Conformance.Addition],
            traited: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> Swift.String? {
            for (file, original) in originals {
                let written = Source::Source.Swift.Conformance.Addition.appended(additions.filter { $0.subject.file == file }, to: original)
                try Fleet.Application.Rename.write(written.text, to: Fleet.Application.Compose.path("\(settling.copy)/\(file)"))
            }
            var build = try await settling.built(everyTrait: true)
            if build.code == 0, traited { build = try await settling.built(everyTrait: false) }
            let diagnostics = Source::Source.Swift.Conformance.Diagnostic.all(in: build.out + "\n" + build.err)
            let sendables = Swift.Set(additions.filter { $0.conformance == .sendable }.map(\.subject.simple))
            let warned = diagnostics.first { diagnostic in diagnostic.sendableSubject.map(sendables.contains) == true }
            if build.code == 0 { return warned?.message }
            return diagnostics.first(where: \.error)?.message ?? Self.said(build.err + "\n" + build.out)
        }

        static func removed(
            _ candidates: [Source::Source.Swift.Conformance.Question],
            copy: Swift.String,
            files: [File.Path],
            products: [Swift.String],
            modules: [Swift.String],
            outside: Swift.Set<Swift.String>,
            probe: Swift.String,
            scratch: Swift.String,
            versions: Swift.String,
            isolated: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> (inferred: Swift.Set<Source::Source.Swift.Conformance.Question>, unsettled: [Source::Source.Swift.Conformance.Question: Swift.String]) {
            var originals: [File.Path: Swift.String] = [:]
            for file in files {
                originals[file] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(copy)/\(file)"))
            }
            var keys = Swift.Set(candidates.map(\.subject.key))
            var asked = candidates
            func ask(
                _ questions: [Source::Source.Swift.Conformance.Question],
                removing keys: Swift.Set<Swift.String>
            ) async throws(Fleet::Fleet.Error) -> (
                answers: [Source::Source.Swift.Conformance.Question: Source::Source.Swift.Conformance.Answer], failure: [Source::Source.Swift.Conformance.Diagnostic]?
            ) {
                for (file, original) in originals {
                    try Fleet.Application.Allocations.put(
                        Source::Source.Swift.Conformance.text(removingSendableFrom: original, keys: keys),
                        at: "\(copy)/\(file)"
                    )
                }
                return try await Self.asked(questions, dependency: copy, products: products, modules: modules, outside: outside, probe: probe, scratch: scratch, versions: versions)
            }
            while !keys.isEmpty {
                let result = try await ask(asked, removing: keys)
                guard let failure = result.failure else {
                    return (Swift.Set(result.answers.filter { $0.value == .holds }.keys).intersection(asked), [:])
                }
                var restored: Swift.Set<Swift.String> = []
                for diagnostic in failure {
                    let qualified = diagnostic.qualified(among: Swift.Set(asked.map(\.subject.key)))
                    for question in asked
                    where diagnostic.message.contains("'\(question.subject.simple)'") || qualified.contains(question.subject.key)
                        || diagnostic.file.description.hasSuffix("/\(question.subject.file)")
                    {
                        restored.insert(question.subject.key)
                    }
                }
                if !isolated {
                    restored.formUnion(Source::Source.Swift.Conformance.needed(failure, among: asked.map(\.subject)))
                }
                guard !restored.isEmpty else {
                    if try await ask(asked, removing: []).failure == nil {
                        let narrowed = try await Source::Source.Swift.Conformance.settled(keys.sorted()) { tried async throws(Fleet::Fleet.Error) in
                            let removed = Swift.Set(tried)
                            let result = try await ask(asked.filter { removed.contains($0.subject.key) }, removing: removed)
                            return result.failure?.first?.message
                        }
                        let removable = Swift.Set(narrowed.kept)
                        guard !removable.isEmpty else { return ([], [:]) }
                        asked = asked.filter { removable.contains($0.subject.key) }
                        let proven = try await ask(asked, removing: removable)
                        return (Swift.Set(proven.answers.filter { $0.value == .holds }.keys).intersection(asked), [:])
                    }
                    let why = failure.prefix(1).map { "\($0.file):\($0.line): \($0.message)" }.joined()
                    return ([], asked.reduce(into: [:]) { $0[$1] = "the copy without the declared Sendable does not build: \(why)" })
                }
                keys.subtract(restored)
                asked.removeAll { restored.contains($0.subject.key) }
            }
            return ([], [:])
        }

        static func traits(of package: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            try Self.traits(dumped: try await Self.dump(of: package))
        }

        static func dump(of package: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let dump = try await Fleet.Application.Sweep.Lint.run(["swift", "package", "--package-path", package, "dump-package"])
            guard dump.code == 0 else { throw .process("the manifest does not evaluate: " + Self.said(dump.err)) }
            return dump.out
        }

        static func traits(dumped text: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            do throws(JSON.Error) {
                return (try JSON.parse(text)["traits"].array ?? []).compactMap { Swift.String($0["name"] as JSON?) }.filter { $0 != "default" }.sorted()
            } catch {
                throw .configuration("the evaluated manifest is not JSON: \(error)")
            }
        }

        static func manifest(dependency: Swift.String, products: [Swift.String], traits: [Swift.String] = []) -> Swift.String {
            let identity = Fleet.Application.Traps.Package(root: dependency).name
            let enabled = traits.isEmpty ? "" : ", traits: [\(traits.map { "\"\($0)\"" }.joined(separator: ", "))]"
            let named = Swift.Array(Swift.Set(products)).sorted().map { "                .product(name: \"\($0)\", package: \"\(identity)\")," }
            return """
                // swift-tools-version: 6.4

                import PackageDescription

                let package = Package(
                    name: "conformance-probe",
                    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
                    dependencies: [
                        .package(path: "\(dependency)"\(enabled)),
                    ],
                    targets: [
                        .target(
                            name: "ConformanceProbe",
                            dependencies: [
                \(named.joined(separator: "\n"))
                            ]
                        ),
                    ],
                    swiftLanguageModes: [.v6]
                )

                """
        }

        static func quoted(_ text: Swift.String) -> Swift.String { "'" + text.split(separator: "'", omittingEmptySubsequences: false).joined(separator: "'\\''") + "'" }

        static func copy(
            _ root: Swift.String,
            to destination: Swift.String,
            build: Swift.String,
            following links: Swift.Bool = false
        ) async throws(Fleet::Fleet.Error) {
            let excluded = Fleet.Application.Traps.Package(root: build).name
            let script =
                "set -o pipefail; rm -rf \(quoted(destination)) && mkdir -p \(quoted(destination)) && tar -C \(quoted(root)) --exclude .build --exclude .git "
                + "--exclude \(quoted(excluded)) \(links ? "-h " : "")-cf - . | tar -C \(quoted(destination)) -xf -"
            let result = try await Fleet.Application.Sweep.Lint.run(["bash", "-c", script])
            guard result.code == 0 else { throw .filesystem("cannot copy the package to \(destination): \(result.err)") }
        }

        package static func absolute(_ path: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            let written = try Fleet.Application.Compose.path(path)
            do throws(File.System.Canonical.Error) {
                return "\(try File.System.Canonical.resolve(written))"
            } catch {
                throw .filesystem("cannot resolve \(path): \(error)")
            }
        }

        static func said(_ output: Swift.String) -> Swift.String {
            let lines = Fleet::Fleet.Composition.Log.plain(output).split(separator: "\n")
            var errors: [Swift.Substring] = []
            for line in lines where (line.hasPrefix("error: ") || line.contains(": error: ")) && !errors.contains(line) {
                errors.append(line)
            }
            return (errors.isEmpty ? Swift.Array(lines.suffix(5)) : Swift.Array(errors.prefix(5))).joined(separator: " ")
        }

        static func unbuilt(_ failure: [Source::Source.Swift.Conformance.Diagnostic], at root: Swift.String) -> Swift.String {
            let told = failure.prefix(5).map { diagnostic in
                guard diagnostic.line > 0 else { return diagnostic.message }
                let place = Fleet.Application.Traps.relative(diagnostic.file.description, to: root)
                return "error: \(diagnostic.message) (\(place):\(diagnostic.line))"
            }
            return "the package does not build: " + told.joined(separator: "; ")
        }

        static func tail(_ text: Swift.String) -> Swift.String {
            text.split(separator: "\n").suffix(5).joined(separator: " ")
        }
    }
#endif
