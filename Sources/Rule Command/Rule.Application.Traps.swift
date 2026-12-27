#if Command
    package import Command
    import Console
    import File_System
    import JSON
    import Process
    import Process_Current
    package import Rule
    import Rule_Reason
    import Rule_Trap

    extension Rule.Application {
        package struct Traps: Sendable, Command::Command.`Protocol` {
            package var again: Swift.Bool = false
            package var build: Swift.String
            package var reasons: Swift.String
            package var json: Swift.Bool

            package init(build: Swift.String = ".build", reasons: Swift.String = Rule::Rule.Reason.file, json: Swift.Bool = false) {
                self.build = build
                self.reasons = reasons
                self.json = json
            }
        }
    }

    extension Rule.Application.Traps {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "traps",
                abstract: "List each place where the package's own code can trap.",
                discussion: """
                    Run it in a package directory, on Linux (rule-codes/Issues#128). It is a trial: nothing decides \
                    on it. It builds the package for debug with every trait and reads the compiler's typed syntax \
                    tree of each module, the rule-codes dependencies included. A place is a force unwrap, try!, \
                    as!, fatalError, precondition, assert, an index, integer arithmetic or a conversion that can \
                    overflow, a range whose bounds can cross, a read of an unowned reference, a call to a function \
                    with a stated precondition (in another package: any function that can trap on what this call hands \
                    over), a write to a count or a buffer that the standard library checks when a closure returns, and \
                    code with no recorded precondition. A call is judged by reading the function again with the \
                    constants, the bounds, the types and the default arguments of that call. A call of a closure, of \
                    a protocol requirement or of a method a subclass overrides is no place by itself: the trap is listed where it is written, in the closure or in the \
                    conformance, in the package that holds it. It is a place where a generic function hands over a \
                    value of its own that the requirement may not accept, such as an index past the end; a function \
                    that hands on its own arguments unchanged passes the question on to its callers. A place is a \
                    finding when the source shows an input that reaches the trap: an argument, a value an initializer \
                    takes untested or a closure the caller gives, with no test of it before the place. A place that \
                    is shown neither to trap nor to be safe is listed apart as undecided. A place is left out when \
                    the source proves it cannot trap: by the guards, loop ranges and value ranges around it, by what \
                    a function it calls needs and gives, by what holds after every write of a stored property that \
                    only its module can write, or by the values every caller of an internal function hands on. A \
                    stored counter that starts at a literal and only moves by literal steps is left out too. A \
                    parameter of a function that is not public is an input only where a caller in the package hands on \
                    an untested input of its own; else the place is undecided. A value that a conformance of the caller gives has the bounds its protocol documents: a \
                    Collection's count is never negative, so a conformance that breaks this is no input, but \
                    underestimatedCount can be, since it is only said to be at most the number of elements. What the \
                    standard library itself does with such an estimate, as in Array(_:) or map of a sequence, is not \
                    listed. What is not read: the branches of #if that this platform \
                    does not compile, test targets, macro expansions, synthesized code and what is marked \
                    @available(*, unavailable), which nothing can call. Exhausted memory and stack are not counted. \
                    A file whose syntax tree the compiler does not print with its module is asked again in a call \
                    of its own; one that still has none is named on standard error, and under unread in the totals of \
                    --json.

                    A package is done when two lists are empty: finding and undecided. Two kinds \
                    of place are done, and the last line counts them: stated, a place whose reason counts with the claim \
                    precondition, so the declaration states what it needs and its callers carry the precondition; and \
                    harmless, a place whose reason counts with the claim safe, which then makes no caller a place, in \
                    this package or above it. The reasons of a dependency are read from \(Rule::Rule.Reason.file) in its \
                    checkout and count by the same rule, so a cause is judged once, in the package that holds it.

                    For a call the output names, after its reason, the places below where the trap is written, the \
                    nearest first and at most \(Rule::Rule.Trap.Listing.most): the package, the file with line and column, \
                    and the name of the place. --json has them all under below; the text names the first and counts the rest.

                    The digest of a place is made of its code and of every declaration of its package that its \
                    declaration reaches, at any depth: the functions, the stored values, constants and computed \
                    properties, and the types, with their inheritance lists, cases and typealiases; for a call also \
                    of the declarations below it that can trap. A second part, behind a hyphen, holds what else can \
                    change such a value, and all that those declarations reach: the code that writes a stored value, \
                    a key path to it included, with every caller of a writer that code outside the package cannot \
                    call; what answers a protocol requirement or overrides a method; the conformances of a type and \
                    the members they give to the standard library; the types that conform to a protocol; and, for a \
                    declaration that code outside the package cannot call, every caller up to the public ones. A \
                    change in any of these ends the reason. The second part needs the whole package, so it is \
                    compared in the package that holds the place, and there the ended reason is listed; a package \
                    above compares the first part. A place that names only constants rests on those alone: \
                    its reason may not rest on a caller or on a condition before the place. What the tool does \
                    not follow, and a safe reason may not rest on: what another package does, its typealiases \
                    included; an associated type that the compiler infers from a member; a member that a protocol \
                    of a library other than the standard library and the fleet's packages asks for; memory \
                    written through an unsafe pointer or cast; \
                    code that a macro writes; the branches of #if that this platform does not compile; and code of \
                    the tests. Two places that get one digest have no reason that counts.

                    A function below that cannot trap, or whose every place has a \
                    written reason with the claim safe, is not part of the digest of a call that only reaches it through \
                    others, so a change there leaves the reason as it is; \
                    a change there that makes it trap ends the reason. So write the reasons of the lowest places first, and \
                    run again before you copy the digest of a call above them. --json prints one JSON object a place, with \
                    its list, one a reason that does not count, and at the end the number of reasons and the totals. The \
                    exit status is 0, or 2 when the package could not be measured.

                    \(Rule.Application.Reasons.help)
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.build,
                    name: .long(.literal("build")),
                    placeholder: "directory",
                    help: .init(abstract: "The build directory (default: .build); the build of this reading is under its folder traps.")
                )
                Command::Command.Option(
                    \.reasons,
                    name: .long(.literal("reasons")),
                    placeholder: "file",
                    help: .init(abstract: "The recorded reasons (default: \(Rule::Rule.Reason.file), when it is there).")
                )
                Command::Command.Flag(
                    \.again,
                    name: .long(.literal("again")),
                    help: .init(abstract: "Read the trees the last run kept, without building: the code has not changed.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object a place, and the totals.")
                )
            }
        }

        package mutating func run() async throws(Rule::Rule.Error) {
            do throws(Rule::Rule.Error) {
                try await listed()
            } catch {
                Console.Output.error("rule codes traps: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private func listed() async throws(Rule::Rule.Error) {
            let start = Swift.ContinuousClock.now
            let root = try Rule.Application.Test.Required.here(json: json).root
            let directory = "\(build.hasPrefix("/") ? build : "\(root)/\(build)")/traps"
            let log = "\(directory)/calls.log"
            if !again {
                for folder in ["out", "debug", "trees"] { Rule.Application.Sweep.remove("\(directory)/\(folder)") }
                let built = try await Rule.Application.Sweep.Lint.run([
                    "swift", "build", "--package-path", root, "--scratch-path", directory, "--enable-all-traits", "-v",
                ])
                guard built.code == 0 else {
                    throw .unmeasured("the package does not build:\n\(Rule.Application.Break.Trial.tail(built.out + built.err))")
                }
                try Rule.Application.Compose.make("\(directory)/trees")
                try Rule.Application.Compose.write(built.out + "\n" + built.err, at: log)
            }
            let invocations = Rule.Application.Traps.Invocation.read(try Rule.Application.Rename.text(at: Rule.Application.Compose.path(log)))
            guard !invocations.isEmpty else { throw .unmeasured("the build printed no call of the compiler") }

            var reader = Rule::Rule.Trap.Listing.Reader()
            var lines = 0
            var packages: [Swift.String: Swift.String] = [:]
            var unread: [Swift.String] = []
            for invocation in invocations {
                guard let (module, package, missing) = try await Self.module(invocation, root: root, directory: directory, again: again) else { continue }
                unread += missing.map { Self.relative($0, to: root) }
                if let package, package.root != root { packages[package.name] = package.root }
                if module.own {
                    for file in module.files { lines += file.text.split(separator: "\n", omittingEmptySubsequences: false).count }
                }
                reader.add(module)
            }
            let recorded = try Rule.Application.Reasons.read(reasons, in: root, claims: Rule::Rule.Reason.Claim.traps)
            var written = packages.compactMapValues(Self.below)
            written[Package(root: root).name] = recorded
            let listing = reader.listing(reasons: written)
            let judged = Rule::Rule.Reason.Judged(recorded, at: Swift.Set(listing.all.map(\.place)))
            show(listing, judged, unread: unread, lines: lines, duration: Swift.ContinuousClock.now - start)
        }

        private static func below(_ root: Swift.String) -> [Rule::Rule.Reason]? {
            do throws(Rule::Rule.Error) {
                return try Rule.Application.Reasons.read(Rule::Rule.Reason.file, in: root, claims: Rule::Rule.Reason.Claim.traps)
            } catch {
                Console.Output.error("rule codes traps: the reasons of \(root) are not read: \(error)\n")
                return nil
            }
        }

        static func module(
            _ invocation: Rule.Application.Traps.Invocation,
            root: Swift.String,
            directory: Swift.String,
            again: Swift.Bool
        ) async throws(Rule::Rule.Error) -> (module: Rule::Rule.Trap.Module, package: Package?, unread: [Swift.String])? {
            let list = invocation.program.first { $0.hasPrefix("@") && $0.hasSuffix(".SwiftFileList") }
            guard let list else { return nil }
            let sources = try Rule.Application.Rename.text(at: Rule.Application.Compose.path(Swift.String(list.dropFirst())))
                .split(separator: "\n")
                .map { Rule.Application.Traps.Invocation.words($0).joined(separator: " ") }
            guard let first = sources.first, !first.contains("/checkouts/swift-") else { return nil }
            let written = sources.filter { !$0.hasPrefix("\(directory)/out/") }
            let package = try written.first.flatMap { path throws(Rule::Rule.Error) in try Package(holding: path) }
            let own = package?.root == root && written.contains { !$0.hasPrefix("\(root)/Tests/") && !$0.hasPrefix("\(root)/.build/") }
            let base = package?.root ?? root
            var files: [(path: Path::Path, tree: Rule::Rule.Trap.Node, text: Swift.String)] = []
            var seen: Swift.Set<Swift.String> = []
            var failure = ""
            func take(_ documents: [Swift.String]) throws(Rule::Rule.Error) {
                for document in documents {
                    let tree = try Rule::Rule.Trap.Node.read(document)
                    guard let path = tree.path?.description, !path.hasPrefix("\(directory)/out/"), seen.insert(path).inserted else { continue }
                    files.append((try Rule.Application.Compose.path(Self.relative(path, to: base)), tree, try Rule.Application.Rename.text(at: Rule.Application.Compose.path(path))))
                }
            }
            func missing() -> [Swift.String] {
                sources.filter { !seen.contains($0) && !$0.hasPrefix("\(directory)/out/") }
            }
            let kept = "\(directory)/trees/\(invocation.module).json"
            var printed: [Swift.String] = []
            if again, File.System.Stat.exists(at: try Rule.Application.Compose.path(kept)) {
                printed = Rule.Application.Traps.Invocation.documents(try Rule.Application.Rename.text(at: Rule.Application.Compose.path(kept)))
            }
            try take(printed)
            if printed.isEmpty {
                let dumped = try await Rule.Application.Sweep.Lint.run(invocation.program)
                printed = Rule.Application.Traps.Invocation.documents(dumped.out + "\n" + dumped.err)
                try take(printed)
                if dumped.code != 0 {
                    failure = Rule.Application.Break.Trial.tail(dumped.err.split(separator: "\n").filter { !$0.hasPrefix("{") }.joined(separator: "\n"))
                    if !missing().isEmpty {
                        let alone = try await invocation.alone(missing(), of: sources, at: "\(directory)/\(invocation.module).files")
                        printed += alone
                        try take(alone)
                    }
                }
                try Rule.Application.Compose.write(printed.joined(separator: "\n"), at: kept)
            }
            let unread = missing()
            if files.isEmpty { throw .unmeasured("the compiler printed no tree of \(invocation.module):\n\(failure)") }
            if !unread.isEmpty {
                Console.Output.error("rule codes traps: not read, the compiler printed no tree: \(unread.joined(separator: ", "))\n")
            }
            return (.init(name: invocation.module, package: Package(root: base).name, own: own, files: files), package, unread)
        }

        private static func relative(_ path: Swift.String, to root: Swift.String) -> Swift.String {
            path.hasPrefix("\(root)/") ? Swift.String(path.dropFirst(root.count + 1)) : path
        }

        private func show(
            _ listing: Rule::Rule.Trap.Listing,
            _ judged: Rule::Rule.Reason.Judged,
            unread: [Swift.String],
            lines: Swift.Int,
            duration: Swift.Duration
        ) {
            let listed =
                listing.places.map { ("finding", $0) } + listing.undecided.map { ("undecided", $0) }
                + listing.stated.map { ("stated", $0) }
            for (list, place) in listed { print(line(list, place, judged)) }
            for line in Rule.Application.Reasons.lines(judged, json: json) { print(line) }
            let thousandths = lines == 0 ? 0 : listing.places.count * 1000 / lines
            if json {
                print(
                    JSON.object([
                        ("findings", .number(listing.places.count)), ("undecided", .number(listing.undecided.count)),
                        ("stated", .number(listing.stated.count)), ("harmless", .number(listing.harmless.count)),
                        ("reasons that count in the packages below", .number(listing.below)), ("lines", .number(lines)),
                        ("findings per 1000 lines", .number(thousandths)), ("milliseconds", .number(duration.milliseconds)),
                        ("unread", .array(unread.map { .string($0) })),
                    ]).serialize()
                )
            } else {
                let left = unread.isEmpty ? "" : "; \(unread.count) files not read"
                print(
                    "\(listing.places.count) findings in \(lines) lines, \(thousandths) per 1,000; \(listing.undecided.count) undecided; done: \(listing.stated.count) stated, \(listing.harmless.count) harmless; \(listing.below) reasons that count in the packages below\(left); \(duration.components.seconds) s"
                )
            }
        }

        private func line(_ list: Swift.String, _ place: Rule::Rule.Trap, _ judged: Rule::Rule.Reason.Judged) -> Swift.String {
            guard json else {
                let code = place.code.split(separator: "\n").first ?? ""
                let rest = place.causes.count > 1 ? " and \(place.causes.dropFirst().count) more" : ""
                let cause = place.causes.first.map { "\tbelow: \($0.package) \($0.file):\($0.line):\($0.column) (\($0.place.name))\(rest)" } ?? ""
                return
                    "\(list)\t\(place.kind.rawValue)\t\(place.file):\(place.line):\(place.column)\t\(code.prefix(80))\t\(place.reason)\t\(place.place.name)\t\(place.place.digest)\t\(judged.said(at: place.place))\(cause)"
            }
            let below = place.causes.map { cause in
                JSON.object([
                    ("package", .string(cause.package)), ("file", .string(cause.file.description)), ("line", .number(cause.line)), ("column", .number(cause.column)),
                    ("place", .string(cause.place.name)), ("digest", .string(cause.place.digest.description)),
                ])
            }
            return JSON.object([
                ("list", .string(list)), ("kind", .string(place.kind.rawValue)), ("file", .string(place.file.description)), ("line", .number(place.line)),
                ("column", .number(place.column)), ("code", .string(place.code)), ("reason", .string(place.reason)),
                ("place", .string(place.place.name)), ("digest", .string(place.place.digest.description)), ("recorded", .string(judged.said(at: place.place))),
                ("below", .array(below)),
            ]).serialize()
        }
    }
#endif
