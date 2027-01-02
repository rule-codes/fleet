#if Command
    internal import Source
    internal import Source_Identity
    internal import Source_Swift
    import Cardinal
    package import Command
    import Console
    import DWARF
    import File_System
    import Git
    import JSON
    import Object_Code
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Counted
    import Fleet_Fork
    import Benchmark
    import Benchmark_Suite
    import Fleet_Reason
    internal import Package

    extension Fleet.Application {
        @Memberwise
        package struct Allocations: Sendable, Command::Command.`Protocol` {
            package var build: Swift.String = ".build"
            package var lines: Swift.Bool = false
            package var all: Swift.Bool = false
            package var check: Swift.Bool = false
            package var count: Swift.Bool = false
            package var json: Swift.Bool = false
            package var path: Swift.String = ""
            package var limit: Limit = 30
            package var inventory: Swift.String = ""
            package var baselines: Swift.String = ""
            package var keep: Swift.String = ""
            package var targets: Swift.String = ""
            package var parts: Swift.UInt16 = 0
            package var jobs: Swift.UInt16 = 0
            package var reasons: Swift.String = ""
            package var repository: Swift.String = ""
            package var state: Swift.Bool = false
            var repeats: Swift.UInt8 = 9
        }
    }

    extension Fleet.Application.Allocations {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "allocations",
                abstract: "Say which Swift functions of a release build can reach a heap allocation.",
                discussion: """
                    Run it in a package directory after `swift build -c release` on macOS. It reads every arm64 \
                    object file of the release build, the package's and its dependencies', so calls between packages \
                    resolve, and builds nothing. For the package of the current directory it prints how many of its \
                    Swift functions can allocate, how many reach code it cannot see, and how many have no allocation \
                    call; --lines adds each function that can allocate with the source lines of those calls, and --all \
                    prints the count of every package of the build. The verdicts are object-code's. The exit \
                    status is 0, or 2 when the objects could not be read.

                    --check is the no-allocations check of a package instead: it finds the \
                    counted suites under Tests (a file guarded by `!DEBUG` that calls `Allocation.Count.measure`), \
                    builds the tests in release, runs those suites with swift-testing's error backtraces off, and \
                    passes when counted tests ran and every count held. Its exit status is 0 on a pass, 1 on a fail \
                    (no counted suite, a failed build, a failed count, or no counted test ran) and 2 when it could not \
                    run.

                    --count counts from outside the package instead: it \
                    reads the public declarations of each library target and writes, for each one it can call, a \
                    counted test into a scratch package under <build>/allocations. Values are built from literals, \
                    the standard library's types (strings, numbers, Bool, Void, optionals, arrays, sets, \
                    dictionaries, ranges, Result), cases, static properties and package initializers; a generic \
                    parameter is given a standard type that meets its requirements, and a parameter that takes a \
                    function gets a closure that captures nothing. A `some P` parameter is a generic parameter that requires P, an `any P` parameter gets \
                    a value of a conforming type, boxed before the count, and an opaque or existential result is \
                    consumed as it is. A target of the package that a product's target exports (`@_exported import`) is counted like the product's own. Hand-written counted calls under \
                    Tests/Allocations/<target>, which the package's manifest does not name, are compiled into that \
                    target's scratch test target, which also takes each Test Support product of the package: each is a file guarded by `#if (os(macOS) || os(Linux)) && !DEBUG` \
                    that extends `Allocations` with tests calling `Self.record("Owner.name(label:)", expected: 0) { \
                    Benchmark.consume(...) }`, and a call it names counts for that declaration. The name is a string literal: in the record, \
                    in a constant, or in the call of a function that passes it on to the record; any other makes the count red, and so does a folder under Tests/Allocations that names no counted target. Tests/Allocations/<test target>, for a test target of the package, holds counted calls that need that target's own \
                    models and files: its Swift files that import no test library are compiled beside them, at their own place, so \
                    a file they find by #filePath is found, with every trait set as a flag and the products they import. Such a \
                    record may have any name, and its expected number is a ceiling. A record names a \
                    declaration by its labels, or by its signature, `Owner.name(label: Int)`, which an overload needs, \
                    with or without backticks; each overload is its own entry, named by its signature, and overloads whose signatures read the same are named with what their where clauses require, `Owner.name(label: E) where S == T`, as the list of declarations not counted prints it. The scratch package \
                    names this one by the GitHub URL of its origin, so it counts the pushed head; with --path <checkout> it reads \
                    that checkout and builds it in edit mode from there, so it counts the checkout as it is, committed or not. \
                    Without --path, when the Swift files of a target in the current folder differ from the pushed head's, the \
                    calls are written from the folder, so it builds and counts the folder in the same way. \
                    It resolves with the package's SwiftPM mirrors (.swiftpm/configuration/mirrors.json), when it has them, and at the versions of \
                    .swiftpm/configuration/versions.json, a Package.resolved that a sweep of a list writes. \
                    It enables every trait the package declares, and each scratch test target takes the Swift settings of its library target \
                    (all but MemberImportVisibility, strictMemorySafety, whose warnings can exhaust the memory of a large package, and those that turn warnings into errors or pass flags); nothing \
                    is written into this package. A hand-written call may count an async declaration: `Self.record` also takes an async \
                    body, which it runs to its end on the counting thread. A count holds the allocations of every thread of the process \
                    while the call runs, until no thread allocates any more, and is the least of up to \(Benchmark.Suite.samples) counts in each of \(Benchmark.Suite.runs) runs of the suite. A call is expected to make no allocation, or at most one when it returns a string or \
                    collection, or a class instance, one more when that collection holds collections, and at most four when it returns a `Mirror`, whose \
                    children the standard library copies into storage of its own. An async method that only forwards to a call on an HTTP interface it \
                    stores, as a generated package's chain of calls does, is expected to make no more than that call, counted just before it over an \
                    interface that answers every request with `{}`. It builds the scratch package in release, takes out each \
                    generated call the compiler refuses, in a macro's expansion too, or whose run stops the process, runs it one call at a time, \
                    gives the run 32 GiB of address space on Linux, so that a call that starts threads without end stops its own process and no other, ends a run when a call takes longer than --limit seconds (default: 30), takes that call out as timed out and runs again, as it does when a test waits longer than twice that and half a minute outside its counted call; \
                    a hand-written call that stops the run or times out is left out by name, and the rest is counted. It prints each \
                    call's count as `held|over<TAB>call<TAB>count<TAB>expected`, then the public declarations not \
                    counted, by reason; when the scratch package does not resolve or build it prints that fault and no call. \
                    The summary line ends with the commit it counted, and with --path, or where the folder \
                    was counted, whether it has uncommitted changes. --json prints instead one JSON object per line: one per call (target, call, \
                    count, expected, verdict held or over, written generated or by hand), one per declaration not counted (target, \
                    declaration, reason, and cause: count by hand when no call could be built for it and none is written by \
                    hand, written call failed when its hand-written call gave no count, tool failed when the compiler refused the tool's call, its run \
                    stopped or it printed no count; count by hand when its call timed out, as one that blocks until another thread stops it does), and last the package's state with its totals; each line names the \
                    counted commit, and with --path, or where the folder was counted, whether it has uncommitted changes. The totals: calls over, \
                    and the declarations neither counted nor excused by a recorded reason, of them those to count by hand and \
                    those the tool failed on. A package passes only when every public call is counted or has a recorded \
                    reason, and every count holds. The state is red when a call is over, a declaration is not counted and has \
                    no reason that counts, or a hand-written call gave no count (its file does not compile, or it printed no \
                    count, timed out or stopped the run; the compiler's first error or the call is named on standard error); \
                    else notrun when its scratch package does not build or run; else green when a call was counted, and \
                    empty when none was. So removing a hand-written call leaves its declaration uncounted, and red, unless \
                    the tool can write the call itself. A reason has the claim uncounted, and the place and digest that \
                    --json prints beside its declaration; the digest is made of the declaration's code. A reason that does \
                    not count is named on standard error. \(Fleet.Application.Reasons.help) A declaration under `#if os(...)`, `#if canImport(...)` or a custom compilation condition, or under a trait's \
                    condition, which reads every trait as enabled, exists here when the compiler that builds the \
                    scratch package says its condition holds; the package's line counts the \
                    ones that do not as `absent`. The exit status is 0 when green or empty, 1 when red or \
                    notbuilt, and 2 when notrun or when it could not run.

                    A package too large for one build is counted in parts. --parts <number> builds and counts that many targets at a \
                    time, --targets <names> only the targets it names, and --jobs <number> bounds the compilers that run at once, so \
                    that a part fits in the memory there is. Each target that was counted is kept under <build>/\(Self.kept), by the \
                    content of the package's commit, its hand-written calls, the compiler and --limit, and a later run with --parts or --targets takes \
                    it from there, so a run that was stopped goes on where it stopped. The output is that of one whole count, over \
                    every target counted so far; while a target is left the state is part, which names those targets, and the exit \
                    status is 2. Only a package whose every target was counted at the same commit is green. Nothing is kept of a \
                    checkout with uncommitted changes. Each run takes the newest dependencies; to go on at those of the run before, \
                    copy <build>/allocations/Package.resolved to .swiftpm/configuration/versions.json first. In a fork each target is kept with its original's counts, and with --baselines the parts are kept \
                    under that folder, so that a run elsewhere goes on with what is left. --keep names the folder the parts are kept in instead.

                    In a fork (rule.codes' inventory, --inventory, or a checkout of \(Fleet.forks)) each call is judged \
                    against the same call of the untouched original at the baseline the inventory states, not against \
                    zero: it is over when the fork allocates more than the original, by any number. The original is \
                    fetched, counted by the same tool with the same calls, hand-written ones included, and its counts \
                    are kept under --baselines for the next run. An overload is compared with the overload of the same \
                    signature. Both sides build their values with the initializers, cases and conforming types they share, in the \
                    original's order. A call that is over is counted again on both sides, each time in a process that \
                    runs nothing else, and judged by the middle of \(Self.processes) such counts, so what other calls left in the \
                    process does not count. A call the original lacks, or one that cannot be counted there on the same \
                    values, is held as above and named. A call's line then ends with what the original gave, and \
                    its expected number is the original's count. A call the inventory lists as an accepted difference, \
                    "allocates `Module.name`: <held> against <original>: <cause>" holds at <held> allocations and is over \
                    above it; the check is red when such an item names no counted call, or its call makes no more than the \
                    original.

                    A call that takes a string or a collection is also counted at \(Source::Source.Swift.Plan.Growth.size) and twice as many \
                    elements: its growth line has the allocation calls and the bytes at both sizes and, on Linux where valgrind is \
                    installed, the instructions the call executes, which callgrind counts in the call alone. A line without \
                    instructions says that they were not counted. When one of these numbers grows by more than two and a half times, the line has \
                    the counts at twice and four times the size instead, so a buffer that first outgrows its room between two \
                    sizes does not read as growth past linear.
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
                    \.lines,
                    name: .long(.literal("lines")),
                    help: .init(abstract: "List each function that can allocate, with the lines of its allocating calls.")
                )
                Command::Command.Flag(
                    \.all,
                    name: .long(.literal("all")),
                    help: .init(abstract: "Print the count of every package of the build.")
                )
                Command::Command.Flag(
                    \.check,
                    name: .long(.literal("check")),
                    help: .init(abstract: "Run the package's counted suites in a release build, and pass when every count held.")
                )
                Command::Command.Flag(
                    \.count,
                    name: .long(.literal("count")),
                    help: .init(abstract: "Count the package's public calls from a scratch package outside it, in release.")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "With --count, print one JSON object per call, per declaration not counted, and for the package.")
                )
                Command::Command.Option(
                    \.path,
                    name: .long(.literal("path")),
                    placeholder: "checkout",
                    help: .init(abstract: "With --count, count this local checkout, committed or not, in place of the pushed head.")
                )
                Command::Command.Option(
                    \.limit,
                    name: .long(.literal("limit")),
                    placeholder: "seconds",
                    help: .init(abstract: "With --count, the seconds one call may take before it is not counted as timed out, from 1 to 65535 (default: 30).")
                )
                Command::Command.Option(
                    \.targets,
                    name: .long(.literal("targets")),
                    placeholder: "names",
                    help: .init(abstract: "With --count, count these library targets alone, separated by commas, and join them with the targets counted before at this commit.")
                )
                Command::Command.Option(
                    \.parts,
                    name: .long(.literal("parts")),
                    placeholder: "number",
                    help: .init(abstract: "With --count, build and count this many targets at a time, and keep each, so that a stopped run goes on where it stopped.")
                )
                Command::Command.Option(
                    \.jobs,
                    name: .long(.literal("jobs")),
                    placeholder: "number",
                    help: .init(abstract: "With --count, the most compilers that run at once (default: as many as swift build takes).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Option(
                    \.keep,
                    name: .long(.literal("keep")),
                    placeholder: "directory",
                    help: .init(abstract: "With --count and --parts or --targets, keep the counted parts in this directory.")
                )
                Command::Command.Option(
                    \.baselines,
                    name: .long(.literal("baselines")),
                    placeholder: "directory",
                    help: .init(abstract: "With --count in a fork, where the original's counts are kept (default: <build>/baselines).")
                )
                Command::Command.Option(
                    \.reasons,
                    name: .long(.literal("reasons")),
                    placeholder: "file",
                    help: .init(abstract: "With --count. \(Fleet.Application.Reasons.options.reasons)")
                )
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "With --count. \(Fleet.Application.Reasons.options.repository)")
                )
                Command::Command.Flag(
                    \.state,
                    name: .long(.literal("state")),
                    help: .init(abstract: "With --count. \(Fleet.Application.Reasons.options.state)")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                if count {
                    Process.Exit.normal(try await counted())
                }
                if check {
                    let verdict = try await verdict()
                    print(verdict.line)
                    code = if case .pass = verdict { 0 } else { 1 }
                    Process.Exit.normal(code)
                }
                try report()
                code = 0
            } catch {
                Console.Output.error("rule codes allocations: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func report() throws(Fleet::Fleet.Error) {
            let root: File.Path
            do throws(File.System.Canonical.Error) {
                root = try File.System.Canonical.resolve(".")
            } catch {
                throw .filesystem("cannot resolve the current directory: \(error)")
            }
            let package = Self.basename("\(root)")
            let objects = try Self.objects(under: "\(build)/out/Intermediates.noindex")
            guard !objects.isEmpty else {
                throw .configuration("no release object files under \(build)/out/Intermediates.noindex: run swift build -c release first")
            }
            let graph: `Object Code`.Graph
            do throws(`Object Code`.Error) {
                graph = try `Object Code`.Graph(reading: objects)
            } catch {
                throw .filesystem("cannot read the object files: \(error)")
            }
            let built = try Self.built(at: root, objects: objects.map(\.label))
            let verdicts = `Object Code`.Allocation.verdicts(of: graph)
            let own = zip(graph.functions, verdicts).filter { Self.isOwnSwift($0.0.name) }.map { function, verdict in
                let folder = Self.package(of: function.object)
                return (owner: folder == built ? package : folder, name: function.name, verdict: verdict)
            }
            let byOwner = own.reduce(into: [package: []]) { $0[$1.owner, default: []].append($1.verdict) }
            for (name, verdicts) in byOwner.sorted(by: { $0.key < $1.key }) where all || name == package {
                let allocate = verdicts.count { if case .allocates = $0 { true } else { false } }
                let unknown = verdicts.count { if case .unknown = $0 { true } else { false } }
                let clean = verdicts.count { if case .clean = $0 { true } else { false } }
                print("\(name): \(allocate) of \(verdicts.count) Swift functions can allocate; \(unknown) unknown; \(clean) with no allocation call found")
            }
            guard lines else { return }
            for function in own.filter({ $0.owner == package }).sorted(by: { $0.name < $1.name }) {
                guard case .allocates(let calls) = function.verdict else { continue }
                print(function.name)
                let places = Swift.Set(calls.compactMap { call in call.line.map { Place(file: $0.file.text, line: $0.line) } })
                for place in places.sorted() { print("    \(place.file):\(place.line)") }
            }
        }

        static func isOwnSwift(_ name: Swift.String) -> Swift.Bool {
            let name = name.hasPrefix("_") ? name.dropFirst() : Swift.Substring(name)
            guard name.hasPrefix("$s"), !name.hasPrefix("$ss") else { return false }
            return !name.hasPrefix("$sS") || name.hasPrefix("$sSo")
        }

        static func package(of object: Swift.String) -> Swift.String {
            let parts = object.split(separator: "/")
            guard let index = parts.firstIndex(of: "Intermediates.noindex"), index + 1 < parts.count else { return "" }
            let folder = parts[index + 1]
            return Swift.String(folder.hasSuffix(".build") ? folder.dropLast(6) : folder)
        }

        static func objects(under directory: Swift.String) throws(Fleet::Fleet.Error) -> [(label: Swift.String, bytes: [Swift.UInt8])] {
            let paths = try Self.files(under: directory) { path in
                path.hasSuffix(".o") && (path.contains("/Release/") || path.contains("/Release-linux-"))
            }
            return try paths.map { path throws(Fleet::Fleet.Error) in (path, try Self.bytes(at: path)) }
        }

        static func bytes(at path: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.UInt8] {
            let file = File(try Fleet.Application.Compose.path(path))
            do throws(Either<File.System.Read.Full.Error, Never>) {
                return try file.read.full { view in
                    var storage: [Swift.UInt8] = []
                    storage.reserveCapacity(view.count)
                    for index in view.indices { storage.append(Swift.UInt8(bitPattern: view[index])) }
                    return storage
                }
            } catch {
                throw .filesystem("cannot read \(path): \(error)")
            }
        }

        static func files(under directory: Swift.String, where holds: (Swift.String) -> Swift.Bool) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let root = try Fleet.Application.Compose.path(directory)
            guard File.System.Stat.exists(at: root) else { return [] }
            var paths: [Swift.String] = []
            do throws(File.Directory.Walk.Error) {
                try File.Directory(root).walk.files { file in
                    let path = "\(file.path)"
                    if holds(path) { paths.append(path) }
                    return .continue
                }
            } catch {
                throw .filesystem("cannot list \(root): \(error)")
            }
            return paths.sorted()
        }

        static func folders(of directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let root = try Fleet.Application.Compose.path(directory)
            guard File.System.Stat.exists(at: root) else { return [] }
            do throws(File.Directory.Contents.Error) {
                return try File.Directory(root).directories().map { "\($0.path)" }.sorted()
            } catch {
                throw .filesystem("cannot list \(root): \(error)")
            }
        }
    }

    extension Fleet.Application.Allocations {
        func counted() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            var (source, countings) = try gathered()
            source.location = try await Self.location(of: source.folder)
            let package = source.package
            guard !Self.empty(countings) || !source.unread.isEmpty else {
                if json {
                    print(
                        JSON.object([
                            ("package", .string(package)), ("state", .string("empty")), ("counted", .number(0)), ("over", .number(0)),
                            ("not counted", .number(0)), ("to count", .number(0)), ("failed", .number(0)),
                            ("places", .number(0)), ("places per list", JSON.object([])),
                        ]).serialize()
                    )
                } else {
                    print("empty: \(package) has no public call")
                }
                return 0
            }
            let question = Fleet.Application.Reasons.Question(
                command: "allocations",
                root: source.folder,
                build: build.hasPrefix("/") ? build : "\(try Fleet.Application.Conformances.absolute("."))/\(build)",
                file: reasons,
                repository: repository,
                claims: Fleet::Fleet.Reason.Claim.allocations
            )
            let slug = try await question.named(stating: state)
            let recorded = try await question.own()
            let scratch = "\(build)/allocations"
            var upstream = await upstream(of: source, beside: countings)
            if case .fetched(var original) = upstream {
                original.share(with: &countings)
                upstream = .fetched(original)
            }
            let settled: Settled
            var counted: [Part]?
            if isParted {
                let joined = try await parted(&countings, source: &source, scratch: scratch, upstream: upstream)
                settled = joined.settled
                counted = joined.parts
            } else {
                settled = try await self.settled(&countings, source: &source, scratch: scratch)
                if settled.isRun { try await Self.execute(&countings, scratch: scratch, limit: limit) }
            }
            let revision = try await Self.revision(of: source, scratch: scratch)
            var baseline: Fleet::Fleet.Counted.Baseline?
            if settled.isRun, let upstream {
                if let counted {
                    baseline = upstream.joined(counted.compactMap(\.baseline))
                } else {
                    baseline = await self.baseline(of: &countings, source: source, scratch: scratch, from: upstream)
                }
            }
            var tally = Tally()
            var lists: [Swift.String] = []
            tally.unwritten = source.unread
            let judged = Fleet::Fleet.Reason.Judged(recorded, at: Swift.Set(countings.flatMap { $0.places.values }))
            let run = settled.isRun ? counted ?? countings.map(Part.init(_:)) : []
            if let slug, state, case .ran = settled {
                let bare = run.flatMap { part in
                    part.missing.filter { $0.reason != Source::Source.Swift.Plan.Refusal.same }.compactMap { part.places[$0.declaration] }
                }
                for row in Fleet.Application.Reasons.rows(bare.filter { judged.reason(at: $0) == nil }, report: "uncounted", of: slug) { print(row) }
                return 0
            }
            var allowance = Allowance(upstream == nil ? .init() : await accepted(of: source))
            tally.absent = Swift.Int(clamping: run.reduce(Cardinal.zero) { $0.add.saturating(Cardinal(UInt(clamping: $1.absent))) }.underlying)
            tally.counted = run.flatMap(\.results).count
            for part in run {
                let results = part.results
                let alone = part.alone
                if settled.isWhole { tally.unwritten += part.failures }
                let missing = part.missing
                let places = part.places
                for (declaration, reason, _) in missing where reason != Source::Source.Swift.Plan.Refusal.same {
                    tally.take(uncounted: reason, recorded: places[declaration].flatMap(judged.reason(at:)) != nil)
                }
                if !json {
                    print(
                        "\(part.target): \(results.count) calls counted (\(results.count { $0.byHand }) by hand), \(missing.count) public declarations not counted, \(part.absent) not on this platform"
                    )
                }
                for result in results {
                    let original = (part.baseline ?? baseline)?.original(of: result.named, alone: alone, on: result.values)
                    let stated = allowance.stated(target: part.target, call: result.call, count: result.count, original: original)
                    let holds = Fleet::Fleet.Counted.Original.holds(count: result.count, expected: result.expected, original: original, stated: stated)
                    if !holds { tally.over += 1 }
                    tally.take(original)
                    if json {
                        print(
                            Self.line(
                                target: part.target,
                                call: result.call,
                                count: result.count,
                                expected: result.expected,
                                byHand: result.byHand,
                                original: original,
                                stated: stated,
                                revision: revision
                            )
                        )
                    } else {
                        var expected = result.expected
                        if case .counted(let before) = original { expected = before }
                        if let stated { expected = stated }
                        let compared = original.map { "\t\($0.text)" } ?? ""
                        print("    \(holds ? "held" : "over")\t\(result.call)\t\(result.count)\t\(expected)\(compared)")
                    }
                }
                let grown = part.growth
                if json {
                    for call in grown {
                        print(Self.line(target: part.target, grown: call, revision: revision))
                    }
                    for (declaration, reason) in part.unsized {
                        print(Self.line(target: part.target, unmeasured: declaration, reason: reason, revision: revision))
                    }
                } else if !grown.isEmpty || !part.unsized.isEmpty {
                    print(
                        "    growth: \(grown.count) calls counted at n and 2n elements, \(grown.count { $0.large.instructions != nil }) with their instructions, \(part.unsized.count) not measured"
                    )
                    for call in grown where call.product != nil {
                        print("    grows with a product of sizes\t\(call.call)")
                    }
                }
                if json {
                    for (declaration, reason, message) in missing {
                        let place = reason == Source::Source.Swift.Plan.Refusal.same ? nil : places[declaration]
                        let recorded = place.flatMap(judged.reason(at:))?.text
                        if place != nil { lists.append(Self.list(recorded: recorded)) }
                        print(
                            Self.line(
                                target: part.target,
                                declaration: declaration,
                                reason: reason,
                                message: message,
                                place: place,
                                code: part.spoken[declaration] ?? "",
                                recorded: recorded,
                                revision: revision
                            )
                        )
                    }
                } else {
                    let reasons = Swift.Dictionary(grouping: missing, by: \.reason).mapValues(\.count)
                    for (reason, number) in reasons.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) }) {
                        print("    not counted: \(number) \(reason)")
                    }
                }
            }
            if case .ran = settled { tally.unwritten += allowance.failures }
            switch settled {
            case .failed(let reasons):
                for reason in reasons { Console.Output.error(reason + "\n") }

            case .stopped(let reason):
                Console.Output.error(reason + "\n")

            case .part(let left):
                Console.Output.error("not counted yet at this commit: \(left.joined(separator: ", "))\n")

            case .notbuilt(let broken, let reasons):
                Console.Output.error("it depends on \(broken.joined(separator: ", ")), which does not compile\n")
                for reason in reasons { Console.Output.error(reason + "\n") }

            case .ran:
                break
            }
            for failure in tally.unwritten { Console.Output.error(failure + "\n") }
            for (reason, fault) in judged.refused {
                Console.Output.error("reason that does not count\t\(reason.place.name)\t\(reason.place.digest)\t\(fault.spelled)\n")
            }
            let verdict = tally.verdict(settled)
            if json {
                let totals: [(Swift.String, JSON)] = [
                    ("package", .string(package)), ("state", .string(verdict)), ("counted", .number(tally.counted)),
                    ("over", .number(tally.over)), ("not counted", .number(tally.missing.count)),
                    ("to count", .number(tally.missing(by: .hand).count)), ("failed", .number(tally.missing(by: .tool).count)),
                    ("recorded", .number(tally.recorded)), ("absent", .number(tally.absent)),
                ]
                let compared: [(Swift.String, JSON)] = baseline.map { [("compared", .string(tally.comparison($0)))] } ?? []
                var reasoned: [(Swift.String, JSON)] = []
                if case .ran = settled {
                    for line in Fleet.Application.Reasons.refused(judged, json: true) { print(line) }
                    reasoned = Fleet.Application.Reasons.closing(lists, judged)
                }
                print(JSON.object(totals + reasoned + compared + (revision?.fields ?? [])).serialize())
            } else {
                let compared = baseline.map { "; \(tally.comparison($0))" } ?? ""
                print(tally.summary(settled, package: package, revision: revision) + compared)
            }
            return verdict == "notrun" || verdict == "part" ? 2 : verdict == "red" || verdict == "notbuilt" ? 1 : 0
        }

        static func checkout(_ path: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String? {
            guard !path.isEmpty else { return nil }
            let folder = try Fleet.Application.Compose.path(path)
            let resolved: File.Path
            do throws(File.System.Canonical.Error) {
                resolved = try File.System.Canonical.resolve(folder)
            } catch {
                throw .filesystem("cannot resolve --path \(path): \(error)")
            }
            guard File(resolved).stat.isDirectory else { throw .configuration("--path \(path) is not a folder") }
            return "\(resolved)"
        }

        static func location(of directory: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            try await Fleet.Application.origin(of: directory).flatMap(Fleet::Fleet.Counted.Scratch.location(ofRemote:))
        }

        static func revision(of source: Source, scratch: Swift.String) async throws(Fleet::Fleet.Error) -> Revision? {
            if let checkout = source.built {
                let head = try await Fleet.Application.Sweep.Lint.run(["git", "-C", checkout, "rev-parse", "HEAD"])
                guard head.code == 0 else { return nil }
                let status = try await Fleet.Application.Sweep.Lint.run(["git", "-C", checkout, "status", "--porcelain"])
                let commit = Swift.String(head.out.filter { !$0.isWhitespace })
                return .init(commit: commit, uncommitted: status.code == 0 ? !status.out.allSatisfy(\.isWhitespace) : nil)
            }
            let resolved = try Fleet.Application.Compose.path("\(scratch)/Package.resolved")
            guard File(resolved).stat.isFile else { return nil }
            return Revision.pinned(try Fleet.Application.Rename.text(at: resolved), identity: source.identity)
        }

        static func empty(_ countings: [Counting]) -> Swift.Bool {
            !countings.contains { $0.declared > 0 || !$0.written.isEmpty }
        }

        static func line(
            target: Swift.String,
            call: Swift.String,
            count: Swift.Int,
            expected: Swift.Int,
            byHand: Swift.Bool,
            original: Fleet::Fleet.Counted.Original? = nil,
            stated: Swift.Int? = nil,
            revision: Revision? = nil
        ) -> Swift.String {
            let holds = Fleet::Fleet.Counted.Original.holds(count: count, expected: expected, original: original, stated: stated)
            var limit = expected
            var compared: [(Swift.String, JSON)] = []
            if case .counted(let before) = original {
                limit = before
                compared = [("original", .number(before))]
            } else if let original {
                compared = [("comparison", .string(original.text))]
            }
            if let stated { limit = stated }
            return JSON.object(
                [
                    ("target", .string(target)), ("call", .string(call)), ("count", .number(count)), ("expected", .number(limit)),
                    ("verdict", .string(holds ? "held" : "over")), ("written", .string(byHand ? "by hand" : "generated")),
                ] + compared + (revision?.fields ?? [])
            ).serialize()
        }

        static func line(target: Swift.String, grown: Counting.Growth, revision: Revision? = nil) -> Swift.String {
            var executed: [(Swift.String, JSON)] = []
            if let small = grown.small.instructions, let large = grown.large.instructions {
                executed = [("small instructions", .number(small)), ("large instructions", .number(large))]
            }
            var product: [(Swift.String, JSON)] = []
            if let together = grown.product {
                product = [
                    ("product", .bool(true)), ("together small", .number(together.small.calls)), ("together large", .number(together.large.calls)),
                    ("together small bytes", .number(together.small.bytes)), ("together large bytes", .number(together.large.bytes)),
                ]
            }
            return JSON.object(
                [
                    ("target", .string(target)), ("growth", .string(grown.call)), ("size", .number(grown.small.size)),
                    ("small", .number(grown.small.calls)), ("large", .number(grown.large.calls)),
                    ("small bytes", .number(grown.small.bytes)), ("large bytes", .number(grown.large.bytes)),
                ] + executed + product + (revision?.fields ?? [])
            ).serialize()
        }

        static func line(target: Swift.String, unmeasured: Swift.String, reason: Swift.String, revision: Revision? = nil) -> Swift.String {
            JSON.object(
                [("target", .string(target)), ("unmeasured", .string(unmeasured)), ("reason", .string(reason))] + (revision?.fields ?? [])
            ).serialize()
        }

        static func line(
            target: Swift.String,
            declaration: Swift.String,
            reason: Swift.String,
            message: Swift.String? = nil,
            place: Source::Source.Identity? = nil,
            code: Swift.String = "",
            recorded: Swift.String? = nil,
            revision: Revision? = nil
        ) -> Swift.String {
            let cause = "\(Source::Source.Swift.Plan.Refusal.Cause(reason: reason))"
            var fields: [(Swift.String, JSON)] = [
                ("target", .string(target)), ("declaration", .string(declaration)), ("reason", .string(reason)), ("cause", .string(cause)),
            ]
            if let message { fields.append(("message", .string(message))) }
            if let recorded { fields.append(("recorded", .string(recorded))) }
            if let place {
                fields += Fleet.Application.Reasons.place("uncounted", list: list(recorded: recorded), at: place, code: code, shared: [])
            }
            return JSON.object(fields + (revision?.fields ?? [])).serialize()
        }

        static func list(recorded: Swift.String?) -> Swift.String { recorded == nil ? "unreasoned" : "reasoned" }

        func settle(
            _ countings: inout [Counting],
            source: Source,
            scratch: Swift.String,
            keepsPins: Swift.Bool = false
        ) async throws(Fleet::Fleet.Error) -> Settled {
            var isBuilt = false
            var passed: Swift.Set<Swift.String> = []
            while true {
                let live = countings.filter(\.live)
                guard !live.isEmpty else { return .ran }
                if !isBuilt || live.contains(where: \.isRevised) {
                    let built = try await build(&countings, source: source, scratch: scratch, keepsPins: keepsPins)
                    if let failure = built.failure { return failure }
                    isBuilt = built.isWhole
                    guard isBuilt else { continue }
                }
                Self.step("running the counted calls" + (passed.isEmpty ? "" : ", past the \(passed.count) that ran before one stopped the run"))
                let run = try await self.run(scratch, of: countings, besides: passed)
                let isWhole = passed.isEmpty
                var crashed: Swift.String?
                var open: [Swift.String] = []
                var timedOut: [Swift.String] = []
                var trapped = false
                var byHand: [Swift.String] = []
                var stuck: Swift.Set<Swift.String> = []
                for index in countings.indices where countings[index].live {
                    let outcome = Benchmark.Suite.Outcome.run(
                        run.text,
                        file: try Fleet.Application.Compose.path(Self.basename(countings[index].file)),
                        suite: countings[index].run
                    )
                    countings[index].take(counted: outcome.counted, expected: outcome.expected)
                    let entries = countings[index].entries
                    countings[index].tests = outcome.tests.reduce(into: [:]) { $0[entries[$1.key] ?? $1.key] = $1.value }
                    countings[index].grown = outcome.grown
                    countings[index].decided = Benchmark.Suite.Platform.decided(
                        run.text,
                        conditions: countings[index].conditions,
                        module: countings[index].module
                    )
                    open = outcome.open
                    if !run.passed, let stopped = outcome.crashed { crashed = stopped }
                    timedOut += outcome.timedOut
                    byHand += countings[index].take(timedOut: outcome.timedOut)
                    stuck.formUnion(countings[index].take(timedOut: outcome.stuck))
                    if !outcome.stuck.isEmpty { timedOut += outcome.stuck }
                    if let value = outcome.trapped, countings[index].take(trapped: value) { trapped = true }
                }
                passed.formUnion(run.begun.dropLast().filter { !open.contains($0) })
                if let call = byHand.first {
                    var isHalted = false
                    for test in open.reversed() where !isHalted { isHalted = try Self.halt(test, why: "timed out", in: &countings) }
                    if isHalted { continue }
                    return .stopped("the hand-written counted call \"\(call)\" timed out")
                }
                for test in stuck.sorted() {
                    guard try !Self.halt(test, why: "timed out", in: &countings) else { continue }
                    return .stopped("the hand-written counted call \"\(test)\" timed out")
                }
                if !timedOut.isEmpty || trapped { continue }
                if run.isSilent {
                    guard let crashed = run.begun.last else { return .stopped("the run of the counted calls ended no test in \(limit.quiet) s") }
                    var isTaken = false
                    for index in countings.indices where countings[index].take(timedOut: [crashed]).isEmpty { isTaken = true }
                    if isTaken { continue }
                    if try Self.halt(crashed, why: "timed out", in: &countings) { continue }
                    return .stopped("the hand-written counted call \"\(crashed)\" timed out")
                }
                guard let crashed else {
                    guard isWhole else {
                        passed = []
                        continue
                    }
                    try await lower(&countings, scratch: scratch)
                    return .ran
                }
                var found = false
                for index in countings.indices where countings[index].take(again: crashed) { found = true }
                if found { continue }
                for index in countings.indices where countings[index].plan.calls.contains(where: { $0.test == crashed }) {
                    found = true
                    countings[index].stopped += countings[index].plan.calls.filter { $0.test == crashed }.map(\.declaration)
                    countings[index].leave(out: [crashed])
                }
                for index in countings.indices where countings[index].take(stopped: crashed) { found = true }
                if !found { found = try Self.halt(crashed, why: "stopped the run", in: &countings) }
                guard found else { return .stopped("the hand-written counted call \"\(crashed)\" stopped the run") }
            }
        }

        private func build(
            _ countings: inout [Counting],
            source: Source,
            scratch: Swift.String,
            keepsPins: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> (isWhole: Swift.Bool, failure: Settled?) {
            try Self.place(countings, source: source, scratch: scratch, keepsPins: keepsPins)
            for index in countings.indices { countings[index].lay() }
            Self.step("building the counted calls of \(countings.count(where: \.live)) targets")
            let build = try await Fleet.Application.Sweep.Lint.run(
                ["swift", "build", "-c", "release", "--build-tests", "--package-path", scratch] + (jobs > 0 ? ["--jobs", "\(jobs)"] : [])
            )
            guard build.code != 0 else { return (true, nil) }
            var removed = false
            for index in countings.indices where countings[index].take(unlinked: build.err + "\n" + build.out) { removed = true }
            if removed { return (false, nil) }
            for index in countings.indices where countings[index].live {
                let name = try Fleet.Application.Compose.path(Self.basename(countings[index].file))
                let outcome = Benchmark.Suite.Outcome.build(build.out + build.err, file: name, suite: countings[index].suite)
                let isUnnamed = countings[index].take(unnamed: build.out + "\n" + build.err)
                let isAmbiguous = countings[index].take(ambiguous: isUnnamed ? [] : outcome.ambiguous)
                let isSelected = countings[index].take(ambiguousMembers: outcome.messages)
                if isUnnamed || isAmbiguous || isSelected {
                    removed = true
                    continue
                }
                guard !outcome.failed.isEmpty else { continue }
                removed = true
                let values = Swift.Set(countings[index].plan.values.map(\.name)).intersection(outcome.failed)
                let before = countings[index].plan.calls
                let growing = countings[index].plan.growth
                countings[index].plan = countings[index].plan.removing(values: values, calls: outcome.failed)
                let grown = Swift.Set(countings[index].plan.growth.map(\.test))
                for call in growing where !grown.contains(call.test) {
                    let message = outcome.messages[call.test] ?? call.uses.lazy.compactMap { outcome.messages[$0] }.first
                    countings[index].unmeasured.append((call.declaration, Source::Source.Swift.Plan.Refusal.refused(growth: message)))
                }
                let kept = Swift.Set(countings[index].plan.calls.map(\.test))
                for call in before where !kept.contains(call.test) {
                    let message = outcome.messages[call.test] ?? call.uses.lazy.compactMap { outcome.messages[$0] }.first
                    countings[index].refused.append((call.declaration, message ?? "a value it is built from was refused"))
                }
            }
            if !removed {
                for index in countings.indices where !countings[index].written.isEmpty {
                    let test = Benchmark.Suite.Package.test(countings[index].library.target)
                    guard let message = Benchmark.Suite.Outcome.written(build.err + "\n" + build.out, test: test, from: "Tests/Allocations") else { continue }
                    removed = true
                    countings[index].written = []
                    countings[index].broken = message
                }
            }
            guard removed else {
                let errors = Benchmark.Suite.Outcome.reasons(build.err + "\n" + build.out, signal: build.signal.map { Swift.Int32(truncatingIfNeeded: $0) })
                let broken = Benchmark.Suite.Outcome.dependencies(build.err + "\n" + build.out, package: source.package)
                return (false, broken.isEmpty ? .failed(errors) : .notbuilt(broken, errors))
            }
            return (false, nil)
        }

        private func lower(_ countings: inout [Counting], scratch: Swift.String) async throws(Fleet::Fleet.Error) {
            for _ in 0..<repeats {
                let filters = try Self.falling(countings)
                if filters?.isEmpty == true { return }
                let run = try await self.run(scratch, of: countings, only: filters ?? [])
                for index in countings.indices where countings[index].live {
                    let outcome = Benchmark.Suite.Outcome.run(
                        run.text,
                        file: try Fleet.Application.Compose.path(Self.basename(countings[index].file)),
                        suite: countings[index].suite
                    )
                    countings[index].lower(outcome)
                }
            }
        }

        func run(
            _ scratch: Swift.String,
            by program: [Swift.String] = ["swift", "test", "-c", "release", "--skip-build"],
            of countings: [Counting] = [],
            besides passed: Swift.Set<Swift.String> = [],
            only filters: [Swift.String] = []
        ) async throws(Fleet::Fleet.Error) -> Run {
            let halted = countings.flatMap(\.halted).map(\.pattern)
            let skipped = Halted.patterns(of: countings.reduce(into: passed) { $0.formUnion($1.skipped) }.sorted())
            let folder = try Fleet.Application.Rename.resolved(scratch)
            let progress = "\(folder)/progress"
            try Self.create(progress)
            try Fleet.Application.Rename.write("", to: Fleet.Application.Compose.path("\(progress)/tests"))
            let run = try await Fleet.Application.Compose().run(
                [
                    "\(Benchmark.Suite.progress)=\(progress)/tests", "SWIFT_BACKTRACE=enable=no", "SWT_SWIFT_ERROR_BACKTRACING_ENABLED=0",
                ] + Self.bounded + program + ["--no-parallel"]
                    + (halted + skipped).flatMap { ["--skip", $0] } + filters.flatMap { ["--filter", $0] },
                shown: "swift test -c release --skip-build --no-parallel",
                in: File.Directory(folder),
                log: "\(folder)/run.log",
                silence: .seconds(limit.quiet),
                watching: progress
            )
            let begun = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(progress)/tests"))
            let names = begun.split(separator: "\n").map { Benchmark.Suite.Outcome.named(Swift.String($0)) }
            return .init(text: run.text, passed: run.status == .exited(code: 0), begun: names)
        }

        #if os(Linux)
            static let room = 33_554_432

            static let bounded = ["sh", "-c", "ulimit -v \(room) && exec \"$@\"", "sh"]
        #else
            static let bounded: [Swift.String] = []
        #endif

        private static func halt(_ test: Swift.String, why: Swift.String, in countings: inout [Counting]) throws(Fleet::Fleet.Error) -> Swift.Bool {
            for index in countings.indices {
                var texts: [Swift.String] = []
                for file in countings[index].written { texts.append(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))) }
                if countings[index].take(halted: test, why: why, among: texts) { return true }
            }
            return false
        }

        static func manifest(of countings: [Counting], source: Source) -> Swift.String {
            let live = countings.filter(\.live)
            return Fleet::Fleet.Counted.Scratch.manifest(
                package: .init(_unchecked: source.package),
                libraries: live.map(\.library),
                traits: source.traits,
                support: source.support,
                location: source.location,
                checkout: source.checkout,
                products: Fleet::Fleet.Counted.Scratch.products(
                    countings.map(\.library),
                    imported: live.reduce(into: [:]) { $0[$1.library.target] = $1.modules.union($1.plan.imports) }
                ),
                foreign: countings.filter { $0.live || !$0.foreign.isEmpty }.reduce(into: [:]) { $0[$1.library.target] = $1.foreign }
            )
        }

        static func place(
            _ countings: [Counting],
            source: Source,
            scratch: Swift.String,
            keepsPins: Swift.Bool = false
        ) throws(Fleet::Fleet.Error) {
            let manifest = Self.manifest(of: countings, source: source)
            if !keepsPins { Fleet.Application.Sweep.remove("\(scratch)/Package.resolved") }
            try Self.create("\(scratch)/Tests")
            var placed: Swift.Set<Swift.String> = []
            let callgrind = "\(scratch)/Sources/\(Benchmark.Callgrind.target)"
            try Self.create("\(callgrind)/include")
            try Self.put(Benchmark.Callgrind.header, at: "\(callgrind)/include/callgrind.h")
            try Self.put(Benchmark.Callgrind.source, at: "\(callgrind)/callgrind.c")
            let counter = "\(scratch)/Sources/\(Benchmark.Suite.Counter.target)"
            try Self.create(counter)
            try Self.put(Benchmark.Suite.Counter.source, at: "\(counter)/Counter.swift")
            try Self.put(manifest, at: "\(scratch)/Package.swift")
            for counting in countings.filter(\.live) {
                let directory = "\(scratch)/Tests/\(Benchmark.Suite.Package.test(counting.library.target))"
                try Self.create(directory)
                try Self.put(counting.suite.text, at: "\(scratch)/\(counting.file)")
                for file in try Self.beside(counting, into: directory, from: source) { placed.insert(file) }
                placed.insert("\(scratch)/\(counting.file)")
                if !counting.shadowed.isEmpty {
                    let names = "\(directory)/\(Benchmark.Suite.names)"
                    try Self.put(counting.names, at: names)
                    placed.insert(names)
                }
                if !counting.conditions.isEmpty {
                    let platform = "\(directory)/Platform.swift"
                    try Self.put(Benchmark.Suite.Platform.probe(counting.conditions, module: counting.module), at: platform)
                    placed.insert(platform)
                }
                let written = "Tests/Allocations/\(counting.library.target)"
                placed.formUnion(
                    try Self.copy(counting.written, from: (source.hand ?? source.checkout).map { "\($0)/\(written)" } ?? written, into: directory)
                )
            }
            try Self.prune("\(scratch)/Tests", keeping: placed)
        }

        static func put(_ text: Swift.String, at file: Swift.String) throws(Fleet::Fleet.Error) {
            let path = try Fleet.Application.Compose.path(file)
            if File(path).stat.isFile, try Fleet.Application.Rename.text(at: path) == text { return }
            try Fleet.Application.Rename.write(text, to: path)
        }

        static func prune(_ directory: Swift.String, keeping files: Swift.Set<Swift.String>) throws(Fleet::Fleet.Error) {
            var kept: Swift.Set<Swift.String> = []
            for file in files { kept.insert("\(try Fleet.Application.Compose.path(file))") }
            for file in try Self.files(under: directory, where: { !kept.contains($0) }) { Fleet.Application.Sweep.remove(file) }
            for folder in try Self.folders(of: directory) where try Self.files(under: folder, where: { _ in true }).isEmpty {
                Fleet.Application.Sweep.remove(folder)
            }
        }

        static func learn(
            _ countings: inout [Counting],
            from checkouts: Swift.String,
            package: Swift.String,
            locations: [Swift.String: Swift.String]
        ) throws(Fleet::Fleet.Error) {
            var modules: [Swift.String: (folder: Swift.String, library: Fleet::Fleet.Counted.Manifest.Library, traits: [Swift.String])] = [:]
            for folder in try Self.folders(of: checkouts) where Self.basename(folder).lowercased() != package.lowercased() {
                let path = try Fleet.Application.Compose.path("\(folder)/Package.swift")
                guard File(path).stat.isFile else { continue }
                let manifest = Fleet::Fleet.Counted.Manifest(try Fleet.Application.Rename.text(at: path))
                for library in manifest.libraries {
                    let module = Package::Package.Module(of: library.target).name
                    if modules[module] == nil { modules[module] = (folder, library, manifest.traits) }
                }
            }
            typealias Read = (types: Source::Source.Swift.Types, passed: [Swift.String])
            func read(_ module: Swift.String, of found: (folder: Swift.String, library: Fleet::Fleet.Counted.Manifest.Library, traits: [Swift.String])) throws(Fleet::Fleet.Error) -> Read {
                var types = Source::Source.Swift.Types()
                var passed: [Swift.String] = []
                for file in try Self.swiftFiles(under: "\(found.folder)/\(found.library.path.description)") {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    types.merge(.known(in: text, module: module, traits: Swift.Set(found.traits)))
                    passed += Source::Source.Swift.passed(in: text)
                }
                return (types, passed)
            }
            var known: [Swift.String: Read] = [:]
            for index in countings.indices {
                var pending = countings[index].imports + countings[index].guarded + countings[index].passed
                var reached: [Swift.String: Source::Source.Swift.Types] = [:]
                while let module = pending.popLast() {
                    guard let found = modules[module], reached[module] == nil else { continue }
                    let read = if let earlier = known[module] { earlier } else { try read(module, of: found) }
                    known[module] = read
                    reached[module] = read.types
                    pending += read.passed
                }
                var more = Source::Source.Swift.Types()
                for (_, types) in reached.sorted(by: { $0.key < $1.key }) { more.merge(types) }
                if !more.declarations.isEmpty || !more.conformances.isEmpty { countings[index].replan(knowing: more) }
                countings[index].foreign = countings[index].modules.sorted().compactMap { module in
                    guard let found = modules[module], let location = locations[Self.basename(found.folder).lowercased()] else { return nil }
                    return ("\(found.library.product)", location)
                }
            }
        }

        static func shown(by targets: [Swift.String: [Swift.String]]) -> [Swift.String: [Swift.String]] {
            targets.mapValues { $0.flatMap(Source::Source.Swift.passed(in:)) }
        }

        static func passed(through imports: Swift.Set<Swift.String>, among targets: [Swift.String: [Swift.String]]) -> [Swift.String] {
            let own = targets.reduce(into: [Swift.String: [Swift.String]]()) { own, target in
                own[Package::Package.Module(of: target.key).name, default: []] += target.value
            }
            var pending = Swift.Array(imports)
            var reached: Swift.Set<Swift.String> = []
            var passed: Swift.Set<Swift.String> = []
            while let module = pending.popLast() {
                guard let shown = own[module], reached.insert(module).inserted else { continue }
                passed.formUnion(shown)
                pending += shown
            }
            return passed.subtracting(own.keys).sorted()
        }

        @discardableResult
        static func copy(_ files: [Swift.String], from root: Swift.String, into directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            var copies: [Swift.String] = []
            let prefix = "\(try Fleet.Application.Compose.path(root))/"
            for file in files {
                let relative = file.hasPrefix(prefix) ? Swift.String(file.dropFirst(prefix.count)) : Self.basename(file)
                let target = "\(directory)/\(Benchmark.Suite.Package.written(relative))"
                let folder = target.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
                try Self.create(folder)
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                try Self.put(text, at: target)
                copies.append(target)
            }
            return copies
        }

        static func mirror(from file: Swift.String, to copy: Swift.String) throws(Fleet::Fleet.Error) {
            Fleet.Application.Sweep.remove(copy)
            let path = try Fleet.Application.Compose.path(file)
            guard File(path).stat.isFile else { return }
            try Self.create(copy.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/"))
            try Fleet.Application.Rename.write(try Fleet.Application.Rename.text(at: path), to: Fleet.Application.Compose.path(copy))
        }

        static func create(_ directory: Swift.String) throws(Fleet::Fleet.Error) {
            let path = try Fleet.Application.Compose.path(directory)
            do throws(File.System.Create.Directory.Error) {
                try File.System.Create.Directory.create(at: path, intermediates: .created)
            } catch {
                throw .filesystem("cannot create \(directory): \(error)")
            }
        }

        static func basename(_ path: Swift.String) -> Swift.String {
            path.split(separator: "/").last.map(Swift.String.init) ?? path
        }

        static func swiftFiles(under directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            try Self.files(under: directory) { $0.hasSuffix(".swift") }
        }

        func gathered() throws(Fleet::Fleet.Error) -> (source: Source, countings: [Counting]) {
            try gathered(at: try Self.checkout(path), written: nil)
        }

        static func step(_ doing: Swift.String) {
            Console.Output.error("\(Self.said)\(doing)\n")
        }

        static let said = "rule codes allocations: "

        static func known(_ text: Swift.String, module: Swift.String, traits: Swift.Set<Swift.String>) -> Source::Source.Swift.Types {
            var types = Source::Source.Swift.Types.known(in: text, module: module, traits: traits)
            types.shadowing = Source::Source.Swift.Types.shadowing(in: text, module: module)
            return types
        }

        func gathered(
            at checkout: Swift.String?,
            written fork: Swift.String?,
            evaluated: Fleet::Fleet.Counted.Manifest? = nil,
            reading: (Swift.String, Swift.String, Swift.Set<Swift.String>) -> Source::Source.Swift.Types = Self.known(_:module:traits:)
        ) throws(Fleet::Fleet.Error) -> (source: Source, countings: [Counting]) {
            let inside = { (relative: Swift.String) in checkout.map { "\($0)/\(relative)" } ?? relative }
            let manifest =
                if let evaluated {
                    evaluated
                } else {
                    Fleet::Fleet.Counted.Manifest(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(inside("Package.swift"))))
                }
            guard let package = manifest.name else { throw .configuration("Package.swift names no package") }
            let traits = manifest.traits
            var texts: [Swift.String: [Swift.String]] = [:]
            var libraries: [(library: Fleet::Fleet.Counted.Manifest.Library, texts: [Swift.String])] = []
            var reached = manifest.libraries
            while !reached.isEmpty {
                let library = reached.removeFirst()
                guard texts[library.target] == nil else { continue }
                let read = try Self.swiftFiles(under: inside(library.path.description)).map { file throws(Fleet::Fleet.Error) in
                    try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                }
                texts[library.target] = read
                libraries.append((library, read))
                reached += manifest.libraries(exporting: read.flatMap(Source::Source.Swift.exported(in:)), of: library.product)
            }
            var stated = Source::Source.Swift.Types()
            let stating = { (relative: Swift.String) in fork.map { "\($0)/\(relative)" } ?? inside(relative) }
            let values = try Fleet.Application.Compose.path(stating(Fleet::Fleet.Counted.values))
            if File(values).stat.isFile {
                stated.values = Source::Source.Swift.values(in: try Fleet.Application.Rename.text(at: values))
            }
            for support in manifest.supporting {
                let module = Package::Package.Module(of: support.target).name
                for file in try Self.swiftFiles(under: inside(support.path.description)) {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    stated.merge(.known(in: text, module: module, traits: Swift.Set(traits)))
                }
            }
            Self.step("reading \(texts.count) targets")
            let elsewhere = texts.sorted { $0.key < $1.key }.map { target, files in
                let module = Package::Package.Module(of: target).name
                var types = Source::Source.Swift.Types()
                for text in files { types.merge(reading(text, module, Swift.Set(traits))) }
                return (target: target, types: types)
            }
            let shown = Self.shown(by: texts)
            var countings: [Counting] = []
            for (position, (library, own)) in libraries.enumerated() {
                Self.step("planning \(position + 1) of \(libraries.count): \(library.target)")
                var declarations: [Source::Source.Swift.Declaration] = []
                var types = Source::Source.Swift.Types()
                var imports: Swift.Set<Swift.String> = []
                var guarded: Swift.Set<Swift.String> = []
                for text in own {
                    declarations += Source::Source.Swift.declarations(in: text, traits: Swift.Set(traits), flags: .accepted)
                    types.merge(Source::Source.Swift.types(in: text))
                    let module = Package::Package.Module(of: library.target).name
                    types.shadowing.merge(Source::Source.Swift.Types.shadowing(in: text, module: module)) { first, _ in first }
                    imports.formUnion(Source::Source.Swift.imports(in: text))
                    guarded.formUnion(Source::Source.Swift.guarded(in: text, traits: Swift.Set(traits), unset: { !manifest.canSet($0) }))
                }
                types.merge(stated)
                for other in elsewhere where other.target != library.target { types.merge(other.types) }
                let written = try Self.swiftFiles(under: stating("Tests/Allocations/\(library.target)"))
                var hands: [Swift.String] = []
                var modules: Swift.Set<Swift.String> = []
                for file in written {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    hands.append(text)
                    modules.formUnion(Source::Source.Swift.written(in: text))
                }
                let records = Benchmark.Suite.Records(in: hands)
                var counting = Counting(library: library, declarations: declarations, types: types, written: written, recorded: records.names)
                counting.unread = records.unread
                counting.imports = imports.sorted()
                counting.guarded = guarded.subtracting(imports).sorted()
                counting.passed = Self.passed(through: imports.union(guarded), among: shown)
                counting.modules = modules
                counting.limit = limit.whole
                countings.append(counting)
            }
            if let product = libraries.first?.library.product {
                for test in manifest.tests {
                    guard let tested = manifest.tested(test, through: product),
                        let counting = try Self.tested(tested, hands: stating("Tests/Allocations/\(test)"), folder: inside(tested.path.description), limit: limit.whole)
                    else { continue }
                    countings.append(counting)
                }
            }
            var read = Source(
                package: package,
                traits: traits,
                support: manifest.support,
                locations: manifest.locations,
                checkout: checkout,
                location: nil,
                hand: fork
            )
            read.read = libraries.map(\.library.path.description) + manifest.supporting.map(\.path.description)
            read.unread = try Self.unread(under: stating("Tests/Allocations"), besides: Swift.Set(countings.map(\.library.target)))
            return (read, countings)
        }

        static func unread(under directory: Swift.String, besides targets: Swift.Set<Swift.String>) throws(Fleet::Fleet.Error) -> [Swift.String] {
            var unread: [Swift.String] = []
            for folder in try Self.folders(of: directory).map(Self.basename) where !targets.contains(folder) {
                guard try !Self.swiftFiles(under: "\(directory)/\(folder)").isEmpty else { continue }
                unread.append("the counted calls in Tests/Allocations/\(folder) are not run: no product reaches a target named \(folder)")
            }
            return unread
        }

        func settled(_ countings: inout [Counting], source: inout Source, scratch: Swift.String) async throws(Fleet::Fleet.Error) -> Settled {
            if let failed = try await prepared(&countings, source: &source, scratch: scratch) { return failed }
            return try await settle(&countings, source: source, scratch: scratch)
        }

        func prepared(_ countings: inout [Counting], source: inout Source, scratch: Swift.String) async throws(Fleet::Fleet.Error) -> Settled? {
            try Self.place(countings, source: source, scratch: scratch)
            let mirrors = Fleet.Application.Sweep.Pinned.file
            try Self.mirror(from: source.checkout.map { "\($0)/\(mirrors)" } ?? mirrors, to: "\(scratch)/\(mirrors)")
            let identity = Benchmark.Suite.Package.identity(of: source.location ?? source.package)
            func editing(_ folder: Swift.String) -> (unedit: [Swift.String], edit: [Swift.String]) {
                Fleet::Fleet.Counted.Scratch.edit(package: identity, checkout: folder, scratch: scratch)
            }
            let given = source.location == nil ? nil : source.checkout
            let isStale = try Self.isEdited(identity, scratch: scratch)
            if given != nil || isStale { _ = try await Fleet.Application.Sweep.Lint.run(editing(given ?? ".").unedit) }
            let versions = "\(source.hand ?? source.folder)/\(Fleet.Application.Sweep.Pinned.listed)"
            let listed = File(try Fleet.Application.Compose.path(versions)).stat.isFile
            if listed { try Self.mirror(from: versions, to: "\(scratch)/\(Fleet.Application.Sweep.Pinned.resolved)") }
            Self.step("resolving the scratch package")
            let resolved = try await Fleet.Application.Sweep.Lint.run(["swift", "package", listed ? "resolve" : "update", "--package-path", scratch])
            guard resolved.code == 0 else {
                let errors = Benchmark.Suite.Outcome.errors(resolved.err + "\n" + resolved.out)
                return .failed(Benchmark.Suite.Outcome.cause(errors).map { [$0] } ?? [])
            }
            source.edited = try Self.differing(source, scratch: scratch)
            if source.edited != nil { Self.step("this folder's Swift files differ from the pushed head's, so the folder is built and counted") }
            if let folder = given ?? source.edited {
                let edited = try await Fleet.Application.Sweep.Lint.run(editing(folder).edit)
                guard edited.code == 0 else {
                    throw .configuration("cannot build \(source.package) from its checkout in the scratch package: \(edited.err)\(edited.out)")
                }
            }
            Self.step("planning again with what the packages beneath declare")
            try Self.learn(&countings, from: "\(scratch)/.build/checkouts", package: source.identity, locations: source.locations)
            return nil
        }
    }
#endif
