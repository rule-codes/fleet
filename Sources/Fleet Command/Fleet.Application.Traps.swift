#if Command
    import Compiler
    import Compiler_Syntax
    internal import Source
    internal import Source_Identity
    import Source_Trap
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Reason

    extension Fleet.Application {
        package struct Traps: Sendable, Command::Command.`Protocol` {
            package var again: Swift.Bool = false
            package var build: Swift.String
            package var reasons: Swift.String
            package var json: Swift.Bool
            package var targets: [Swift.String] = []
            package var repository: Swift.String = ""
            package var state: Swift.Bool = false

            package init(build: Swift.String = ".build", reasons: Swift.String = "", json: Swift.Bool = false) {
                self.build = build
                self.reasons = reasons
                self.json = json
            }
        }
    }

    extension Fleet.Application.Traps {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "traps",
                abstract: "List each place where the package's own code can trap.",
                discussion: """
                    Run it in a package directory, on Linux. It is a trial: nothing decides \
                    on it. It builds the package for debug with every trait and reads the compiler's typed syntax \
                    tree of each module, the \(Fleet.organization) dependencies included. A place is a force unwrap, try!, \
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
                    stored counter that starts at a literal and only moves by literal steps is left out too. Arithmetic \
                    of a type that is only known to conform to FloatingPoint is left out, for it rounds where a whole \
                    number overflows, and a call is read with what the caller knows of its types. An index \
                    of one InlineArray lies in every other of the same number of elements. A \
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
                    --json. The build and the trees are kept under the build directory. A later run builds what changed and \
                    reads again only the modules that the build compiled again, for their sources, their arguments or a \
                    module they use changed, and those whose sources, or the sources of a module they use, are no longer \
                    the ones the kept tree was made from, as after another build in that folder; the answer is that of a run from nothing. Delete the folder traps to start from nothing.

                    --target lists only the places of the target it names, and builds and reads only that target and what \
                    it uses, so its time follows them and not the package; repeat it for several. Another target of the \
                    package can be a caller or a writer of a declaration with access package, and is then not read. \
                    A place that rests on such a declaration is marked: a whole run may give it another digest, and \
                    may list an undecided one as a finding. A reason counts for it by the first part of its digest. \
                    Every other place has the verdict, the reason and the digest of a whole run. A target that no other \
                    target uses has no marked place.

                    A place needs no written reason, and is counted as stated, where the declaration carries the \
                    condition by itself: a call, an index or a precondition on an unchanged parameter, in a function or \
                    subscript that is @unsafe or that answers a requirement of the standard library whose documentation \
                    states the condition, such as index(after:) of a Collection. Its callers stay places.

                    A package is done when two lists are empty: finding and undecided. Two kinds \
                    of place are done, and the last line counts them: stated, a place whose reason counts with the claim \
                    precondition, so the declaration states what it needs and its callers carry the precondition; and \
                    harmless, a place whose reason counts with the claim safe, which then makes no caller a place, in \
                    this package or above it. The reasons of each package of the fleet below are asked for in the same question, \
                    under the address its checkout came from, and count by the same rule, so a cause is judged once, in the package that holds it.

                    For a call the output names, after its reason, the places below where the trap is written, the \
                    nearest first and at most \(Source::Source.Trap.Listing.most): the package, the file with line and column, \
                    and the name of the place. --json has them all under below; the text names the first and counts the rest.

                    The digest of a place is made of its code and of every declaration of its package that its \
                    declaration reaches, at any depth: the functions, the stored values, constants and computed \
                    properties, and the types, with their inheritance lists, cases and typealiases; for a call also \
                    of the declarations below it that can trap. A type inside another type is reached only where the code \
                    names that other type or stands in it or in a type below it, so a trait that brings another type \
                    of the same name leaves the digest as it is. A second part, behind a hyphen, holds what else can \
                    change such a value, and all that those declarations reach: the code that writes a stored value, \
                    a key path to it included, with every caller of a writer that code outside the package cannot \
                    call; what answers a protocol requirement or overrides a method; the conformances of a type and \
                    the members they give to the standard library; the types that conform to a protocol, and for a call of a \
                    requirement on a generic value their code that can trap; and, for a \
                    declaration that code outside the package cannot call, every caller up to the public ones. A \
                    change in any of these ends the reason, but not a change in a target of the package that the target of \
                    the place does not use, unless a caller or a writer named here is in it or uses it. The second part needs the whole package, so it is \
                    compared in the package that holds the place, and there the ended reason is listed; a package \
                    above compares the first part. A place that names only constants rests on those alone: \
                    its reason may not rest on a caller or on a condition before the place. What the tool does \
                    not follow, and a safe reason may not rest on: what another package does, its typealiases \
                    included; an associated type that the compiler infers from a member; a member that a protocol \
                    of a library other than the standard library and the fleet's packages asks for; memory \
                    written through an unsafe pointer or cast; \
                    code that a macro writes; the branches of #if that this platform does not compile; the memory \
                    size, stride or alignment of a type (MemoryLayout), which changes with its stored properties; \
                    and code of the tests. Two places that get one digest have no reason that counts, and the output says so. A \
                    reason whose place the tool itself shows to be safe is not needed, and the output says that too.

                    A function below that cannot trap, or whose every place has a \
                    written reason with the claim safe, is not part of the digest of a call that only reaches it through \
                    others, so a change there leaves the reason as it is; \
                    a change there that makes it trap ends the reason. So write the reasons of the lowest places first, and \
                    run again before you copy the digest of a call above them. Functions that reach each other are one \
                    here: the digest of a call within such a loop covers the whole loop, whether or not its other calls \
                    have a reason, so their reasons are written together. --json prints one JSON object a place, with \
                    its list and, for a stated place that needs no reason, carried, one a reason that does not count, and at the end the numbers of places and reasons and the totals. The \
                    exit status is 0, or 2 when the package could not be measured, as when no line of its own sources was read.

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
                    help: .init(abstract: "The build directory (default: .build); the build of this reading is under its folder traps.")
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
                    \.targets,
                    name: .long(.literal("target")),
                    placeholder: "target",
                    help: .init(abstract: "List only the places of this target; only it and what it uses are built. Repeat it.")
                )
                Command::Command.Flag(
                    \.again,
                    name: .long(.literal("again")),
                    help: .init(abstract: "Read what the last run kept, without building: the code has not changed.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object a place, and the totals.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                try await listed()
            } catch {
                Console.Output.error("rule codes traps: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private func listed() async throws(Fleet::Fleet.Error) {
            let start = Swift.ContinuousClock.now
            let root = try Fleet.Application.Test.Required.here(json: json).root
            let directory = "\(build.hasPrefix("/") ? build : "\(root)/\(build)")/traps"
            let question = Fleet.Application.Reasons.Question(
                command: "traps",
                root: root,
                build: build,
                file: reasons,
                repository: repository,
                claims: Fleet::Fleet.Reason.Claim.traps
            )
            let slug = try await question.named(stating: state)
            let kept = Kept(directory: directory)
            let part = targets.isEmpty ? nil : try await Part(root: root, targets: targets)
            if !again { try await kept.build(root, targets: part?.targets ?? []) }
            let invocations = try kept.invocations(of: part?.targets ?? [])
            try await kept.dump(invocations)
            var reader = Source::Source.Trap.Listing.Reader()
            var lines = 0
            var packages: [Swift.String: Swift.String] = [:]
            var unread: [Swift.String] = []
            for invocation in invocations {
                guard let (module, package, missing) = try await Self.module(invocation, root: root, directory: directory) else { continue }
                unread += missing.map { Self.relative($0, to: root) }
                if let package, package.root != root { packages[package.name] = package.root }
                if module.own {
                    for file in module.files where part?.holds(file.path.description) ?? true {
                        lines &+= file.text.split(separator: "\n", omittingEmptySubsequences: false).count
                    }
                }
                reader.add(module)
            }
            if lines == 0 { try await Self.empty(root) }
            let (recorded, below) = try await question.all(below: packages)
            var written = below
            written[Package(root: root).name] = recorded
            var listing = reader.listing(reasons: written.mapValues(Self.stated), exposed: part?.exposed ?? [])
            let shared = Fleet.Application.Reasons.shared(listing.all.map(\.place))
            if let part { listing = listing.filtered { part.holds($0.file.description) } }
            let held = recorded.filter { part?.holds($0.place.name) ?? true }
            let judged = Fleet::Fleet.Reason.Judged(held, at: Swift.Set((listing.stated + listing.harmless).map(\.place)), faults: listing.faults.mapValues(Self.fault))
            if state, let slug {
                let bare = listing.places + listing.undecided
                let stated = bare.filter { !$0.partial && !shared.contains($0.place) }.map(\.place)
                for row in Fleet.Application.Reasons.rows(stated, report: "traps", of: slug) { print(row) }
                let rest = bare.count - stated.count
                if rest > 0 {
                    Fleet.Application.Reasons.say("rule codes traps: \(rest) places without a reason have no row: only a whole run decides their digest, or another place has the same")
                }
                return
            }
            show(listing, judged, shared: shared, unread: unread, lines: lines, duration: Swift.ContinuousClock.now - start)
        }

        private static func empty(_ root: Swift.String) async throws(Fleet::Fleet.Error) {
            let listed = try await Fleet.Application.Sweep.Lint.run(["git", "-C", root, "ls-files", "--", "Sources/*.swift"])
            if listed.code == 0, !listed.out.isEmpty { throw .unmeasured("no line of the package's own sources was read, and git holds some under Sources") }
        }

        static func module(
            _ invocation: Fleet.Application.Traps.Invocation,
            root: Swift.String,
            directory: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (module: Source::Source.Trap.Module, package: Package?, unread: [Swift.String])? {
            guard let sources = try invocation.sources() else { return nil }
            let written = sources.filter { !$0.hasPrefix("\(directory)/out/") }
            let compiled = Swift.Set(written)
            let package = try written.first.flatMap { path throws(Fleet::Fleet.Error) in try Package(holding: path, among: compiled) }
            let own = package?.root == root && written.contains { !$0.hasPrefix("\(root)/Tests/") && !$0.hasPrefix("\(root)/.build/") }
            let base = package?.root ?? root
            var files: [(path: Path::Path, tree: Compiler.Syntax, text: Swift.String)] = []
            var seen: Swift.Set<Swift.String> = []
            let kept = Kept(directory: directory)
            var failure = ""
            let documents: [Swift.String]
            if let held = try kept.documents(of: invocation) {
                documents = held
            } else {
                (documents, failure) = try await kept.dump(invocation, of: sources)
            }
            for document in documents {
                let tree = try Self.tree(document)
                guard let path = tree.path?.description, !path.hasPrefix("\(directory)/out/"), seen.insert(path).inserted else { continue }
                files.append((try Fleet.Application.Compose.path(Self.relative(path, to: base)), tree, try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(path))))
            }
            let unread = sources.filter { !seen.contains($0) && !$0.hasPrefix("\(directory)/out/") }
            if files.isEmpty { throw .unmeasured("the compiler printed no tree of \(invocation.module):\n\(failure)") }
            if !unread.isEmpty {
                Console.Output.error("rule codes traps: not read, the compiler printed no tree: \(unread.joined(separator: ", "))\n")
            }
            let shims = try Self.shims(below: base)
            return (.init(name: invocation.module, package: Package(root: base).name, own: own, files: files, shims: shims), package, unread)
        }

        private static func tree(_ text: Swift.String) throws(Fleet::Fleet.Error) -> Compiler.Syntax {
            do throws(Compiler.Syntax.Error) {
                return try Compiler.Syntax.read(text)
            } catch {
                throw switch error {
                case .json(let reason): .unmeasured("the compiler's syntax tree is not JSON: \(reason)")
                }
            }
        }

        static func stated(_ reasons: [Fleet::Fleet.Reason]) -> [Source::Source.Trap.Reason] {
            reasons.compactMap { reason in
                switch reason.claim {
                case .safe: .init(place: reason.place, claim: .safe)
                case .precondition: .init(place: reason.place, claim: .precondition)
                default: nil
                }
            }
        }

        static func fault(_ fault: Source::Source.Trap.Reason.Fault) -> Fleet::Fleet.Reason.Fault {
            switch fault {
            case .shared: .shared
            case .needless: .needless
            }
        }

        static func shims(below base: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            var headers: [(name: Swift.String, text: Swift.String)] = []
            for header in try Fleet.Application.Allocations.files(under: "\(base)/Sources", where: { $0.hasSuffix(".h") }) {
                let name = header.split(separator: "/").last.map(Swift.String.init) ?? header
                headers.append((name, try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(header))))
            }
            return Source::Source.Trap.Shim.total(in: headers)
        }

        static func relative(_ path: Swift.String, to root: Swift.String) -> Swift.String {
            let folder = "\(root)/"
            return path.hasPrefix(folder) ? Swift.String(path.dropFirst(folder.count)) : path
        }

        private func show(
            _ listing: Source::Source.Trap.Listing,
            _ judged: Fleet::Fleet.Reason.Judged,
            shared: Swift.Set<Source::Source.Identity>,
            unread: [Swift.String],
            lines: Swift.Int,
            duration: Swift.Duration
        ) {
            let listed =
                listing.places.map { ("finding", $0) } + listing.undecided.map { ("undecided", $0) }
                + listing.stated.map { ("stated", $0) } + listing.harmless.map { ("harmless", $0) }
            for (list, place) in listed { print(line(list, place, judged, shared: shared)) }
            for line in json ? Fleet.Application.Reasons.refused(judged, json: true) : Fleet.Application.Reasons.lines(judged, json: false) { print(line) }
            let partial = listed.count { $0.1.partial }
            let thousandths = lines > 0 ? listing.places.count &* 1000 / lines : 0
            if json {
                print(
                    JSON.object(
                        [
                            ("findings", .number(listing.places.count)), ("undecided", .number(listing.undecided.count)),
                            ("stated", .number(listing.stated.count)), ("harmless", .number(listing.harmless.count)),
                            ("reasons that count in the packages below", .number(listing.below)), ("lines", .number(lines)),
                            ("findings per 1000 lines", .number(thousandths)), ("milliseconds", .number(duration.milliseconds)),
                        ] + Fleet.Application.Reasons.closing(listed.map(\.0), judged) + [
                            ("unread", .array(unread.map { .string($0) }))
                        ] + (partial == 0 ? [] : [("only a whole run gives", .number(partial))])
                    ).serialize()
                )
            } else {
                let left = unread.isEmpty ? "" : "; \(unread.count) files not read"
                let marked = partial == 0 ? "" : "; \(partial) places only a whole run decides"
                print(
                    "\(listing.places.count) findings in \(lines) lines, \(thousandths) per 1,000; \(listing.undecided.count) undecided; done: \(listing.stated.count) stated, \(listing.harmless.count) harmless; \(listing.below) reasons that count in the packages below\(left)\(marked); \(duration.components.seconds) s"
                )
            }
        }

        private func line(
            _ list: Swift.String,
            _ place: Source::Source.Trap,
            _ judged: Fleet::Fleet.Reason.Judged,
            shared: Swift.Set<Source::Source.Identity>
        ) -> Swift.String {
            guard json else {
                let code = place.code.prefix { $0 != "\n" }
                let rest = place.causes.count > 1 ? " and \(place.causes.dropFirst().count) more" : ""
                let cause = place.causes.first.map { "\tbelow: \($0.package) \($0.file):\($0.line):\($0.column) (\($0.place.name))\(rest)" } ?? ""
                let marked = place.partial ? "\tonly a whole run decides its digest" : ""
                return
                    "\(list)\t\(place.kind.rawValue)\t\(place.file):\(place.line):\(place.column)\t\(code.prefix(80))\t\(place.reason)\t\(place.place.name)\t\(place.place.digest)\t\(judged.said(at: place.place))\(cause)\(marked)"
            }
            let below = place.causes.map { cause in
                JSON.object([
                    ("package", .string(cause.package)), ("file", .string(cause.file.description)), ("line", .number(cause.line)), ("column", .number(cause.column)),
                    ("place", .string(cause.place.name)), ("digest", .string(cause.place.digest.description)),
                ])
            }
            let head = Fleet.Application.Reasons.place(
                "traps",
                list: list,
                at: place.place,
                file: place.file.description,
                line: place.line,
                code: place.code,
                shared: shared
            )
            return JSON.object(
                head + [
                    ("kind", .string(place.kind.rawValue)), ("column", .number(place.column)), ("reason", .string(place.reason)),
                    ("recorded", .string(judged.said(at: place.place))), ("below", .array(below)),
                ] + (place.partial ? [("only a whole run decides its digest", JSON.bool(true))] : [])
                    + (list == "stated" && judged.reason(at: place.place) == nil ? [("carried", JSON.bool(true))] : [])
            ).serialize()
        }
    }
#endif
