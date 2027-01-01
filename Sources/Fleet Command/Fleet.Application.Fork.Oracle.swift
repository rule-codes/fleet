#if Command
    package import Command
    import Console
    import Environment
    import File_System
    import Git
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Path
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Fleet_Source_Workspace
    import Fleet_Sweep

    extension Fleet.Application.Fork {
        @Memberwise
        package struct Oracle: Sendable, Command::Command.`Protocol` {
            package var directories: [Swift.String] = []
            package var work: Swift.String = ""
            package var output: Swift.String = ""
            package var inventory: Swift.String = ""
            package var comparison: Swift.String = ""
            package var silence: Swift.Int = 600
            var more: Swift.Int = Fleet::Fleet.Fork.Oracle.Load.more
            var limit: Swift.Duration = Fleet::Fleet.Fork.Oracle.Load.limit
        }
    }

    extension Fleet.Application.Fork.Oracle {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "oracle",
                abstract: "Build and run the upstream's tests against the fork, and write each gap.",
                discussion: """
                    Each directory is the checkout of a fork (default: the current directory); the forks are checked \
                    in the order given, so name a fork after the forks it depends on. A fork's row in rule.codes' \
                    inventory, found by origin's address, names its upstream and the version it matches. The command \
                    clones the upstream at that version's tag into the work directory and writes a package there: the \
                    fork's manifests and links to the fork's files, with the upstream's Tests in the place of the \
                    fork's; a test target under Tests that the upstream has not stays beside them, and so does a folder of the fork's Tests \
                    that the upstream has not and that holds no source file, such as one of headers. Where the \
                    original's library does not compile on this platform, and census does not state that it does, the fork's own Tests stay \
                    in place, a failed test is judged against the README alone, and the output says so and shows each line in which the \
                    fork's test files are not the original's. A test target with a dot in its name gets the name of its module on Linux, \
                    where SwiftPM cannot run it otherwise. Where the upstream's manifest \
                    declares no test target, as where its tests are in an Xcode project, the fork's test targets whose sources the \
                    upstream holds under Tests are the original's. An upstream's test target may also be a folder beside Tests, such as BoxTests, or one in another folder, such as Box/Tests. Nothing in the fork's checkout is written. It builds the tests; each test file with a \
                    compiler's error is set aside and the rest is built again, round after round, until what is left \
                    compiles. A test file set aside that does not compile in the untouched original either is replaced by the fork's file \
                    of the same path, and the output shows the difference between the two. Then it runs the tests in parallel, so that XCTest writes its report too, and counts \
                    the upstream's tests and the fork's own that ran. A test that ends its process takes the tests that share the process \
                    with it: each test that is listed and has no result runs again apart from the rest, in halves, until the \
                    test that ends its process stands alone. It counts as a failed test, and every other test gives its result. A test that failed beside the others \
                    runs again alone, up to 50 of them: one that then fails too is a gap. \
                    One that passes alone is judged under the same load: the original's whole suite runs the same way, up to 3 times, \
                    and where the test fails there too it is named and is no gap. Where it never does, or the original does not run here, the fork's \
                    whole suite runs up to 3 times more: a test that fails again, or gives no result, is a gap, and one that does not is named with the counts of both \
                    sides and is no gap. Where the original runs, a test the fork fails again first runs together with the other tests that failed beside it, \
                    each in its own process, up to 10 rounds on the original and then as many on the fork: where the original fails it there too, it is named \
                    with both counts and is no gap. Where a test would still be a gap then, the original's whole suite runs up to 20 times more, until it \
                    has failed there too or 20 minutes have gone to these runs: one that then fails there is named with both counts and is no gap. \
                    A performance test that failed for the spread of its times alone runs alone up to 3 times instead: one that passes once is named as such, \
                    and one whose times spread every time is named as not measured and is no gap. Any other error of such a test keeps it a failed test. \
                    The output has the error lines of every failed test. When tests fail alone too, it reads \
                    from census the tests that failed in the untouched original on this platform, at the baseline census states for the version the fork matches; a test on that \
                    list is no gap. Where a test that failed is not on the list, as where this machine has what the one that measured it had not, or census has no such list, \
                    or one cut short by a crash or a compiler's error, it runs the upstream's tests at its tag \
                    the same way, in a fresh clone, whose manifest gets the fork's test targets where the upstream's declares none, with the fork's file in the place of one that does not compile there; a test that fails there too is no gap. Each test that is no gap for failing in the original is named with what showed it: census's list, or the original \
                    run on this machine. Where the original cannot be run, the fork is judged by census's list, and the output says so. \
                    The tests run with the original's default traits. Where the original declares traits that are off by default and that a \
                    test target's dependencies or settings, or an `#if` in a test file, name, all of it runs once more with those on too; where the \
                    package does not build with them all together, once more for each. A gap of such a run names its traits; a trait that the fork does not declare is a gap. The counts are those of \
                    the run with the most tests, so each test counts once. \
                    A test that XCTest skips counts as skipped, not as passed. \
                    A run is ended when it has written no output and no test event for --silence seconds, or has taken an hour. The output \
                    then says that the time limit ended it and names the tests that had started and not ended. A hang of the Swift \
                    Testing half makes that half run once more one test at a time; it is no gap only when every test then runs and \
                    passes and the original's half hangs beside each other too. \
                    Where the original does not build with the versions its Package.resolved pins, it is laid and built once more without that file, \
                    and the output says so with the first error. A gap is a test target of the upstream that the \
                    fork's manifest does not declare, a compiler's error in a test file, a test case that fails, or a run that does \
                    not end. A file set aside in one round can break the files that use it, so a gap of a later round \
                    may follow from an earlier one; each gap says its round. The gaps are written as JSON Lines to \
                    --output (default: gaps.jsonl in the first fork's work directory), and the builds' and the run's output to \
                    logs in the work directory. An error in the fork's own files stops the command. The revision that each package was resolved at is printed as \
                    SwiftPM prints it. rule.codes' inventory lists the fork's accepted differences; the file is public and needs no sign-in, and where \
                    rule.codes cannot be reached the command stops with status 2 and takes a copy with --inventory. Where the inventory \
                    states none with a kind, the fork's README lists them under a heading `## What differs from …`. Each is one item that \
                    starts with the gap's kind and its subject in code: "- test `Suite.name`: reason" (a target's \
                    name, a test file or its directory, a test or its suite; `run` with any subject). An item whose subject \
                    is followed by "on Linux", "on macOS" or "on Windows", in any case of letters, as in "- test `Suite.name` on Linux: reason", \
                    holds on that platform alone, for a test that fails only there: on another it accepts no gap and is \
                    no finding. A gap that an \
                    item lists is written with `listed`; an item of these kinds without a gap is a finding of kind \
                    `listed`. An item that starts with another word before its code span, or that names another platform, \
                    accepts nothing and is a finding of kind `unread` that names its line and the word; other text under the heading is written as \
                    `unchecked`. Two kinds state what this command does not judge, and are no gap and no finding: \
                    "- slower `Module.name`: the factor, the cause and its share" for speed, and "- behaviour `Module.name`: what \
                    differs" for what no declaration and no test shows. An input that the fork still sends to the \
                    upstream's engine, or to a framework the upstream used, because a rule.codes package cannot take it yet, \
                    is an item "- fallback `Module.name`: the input, and the issue" under the same heading. It is no gap and no \
                    accepted difference: it is written with the kind `fallback`, and a line says that the fork is not finished and \
                    names each such item. The issue is an open one of a rule.codes package, as owner/name#number or its URL; \
                    an item without one is a finding. The exit status is 0 when every gap \
                    is listed, every listed item has a gap, every item is read and every fallback names its open issue, 1 otherwise, 2 when the oracle could not run.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.work,
                    name: .long(.literal("work")),
                    placeholder: "directory",
                    help: .init(abstract: "Where each fork gets a directory for its upstream's clone and its package (default: under TMPDIR).")
                )
                Command::Command.Option(
                    \.output,
                    name: .long(.literal("output")),
                    placeholder: "file",
                    help: .init(abstract: "The file the gaps are written to, as JSON Lines.")
                )
                Command::Command.Option(
                    \.silence,
                    name: .long(.literal("silence")),
                    placeholder: "seconds",
                    help: .init(abstract: "End a test run that writes no output and no test event for this many seconds (default: 600).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Option(
                    \.comparison,
                    name: .long(.literal("comparison")),
                    placeholder: "path",
                    help: .init(abstract: "A local copy of census's comparison of the fork with its original (default: fetched from rule.codes).")
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.directories,
                    name: "directories",
                    placeholder: "directory",
                    arity: .atLeast(0),
                    help: .init(abstract: "A fork's checkout (default: the current directory).")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                var lines = ""
                var file = output
                var failed = false
                for directory in directories.isEmpty ? ["."] : directories {
                    let checked = try await check(directory)
                    lines += checked.lines
                    if checked.failed { failed = true }
                    if file.isEmpty { file = "\(checked.work)/gaps.jsonl" }
                    try Fleet.Application.Compose.write(lines, at: file)
                }
                print("rule codes fork oracle: the gaps are in \(file)")
                code = failed ? 1 : 0
            } catch {
                Console.Output.error("rule codes fork oracle: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }
    }

    extension Fleet.Application.Fork.Oracle {
        static let left: Swift.Set<Swift.String> = ["Tests", ".build", ".git", ".source", ".swiftpm", "Package.resolved"]

        static let rounds: Swift.Int = 40

        func check(
            _ directory: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (lines: Swift.String, work: Swift.String, failed: Swift.Bool, shared: [Swift.String]) {
            let (subject, checkout) = try await Fleet.Application.Fork.subject(of: directory, inventory: inventory)
            let repository = subject.repository.description
            let revision = subject.revision.description
            let work = try Fleet.Application.Fork.work(self.work, tool: "oracle", for: repository)
            let first = try await judge(subject, checkout, work: work)
            var judged = [first]
            var gaps = first.gaps
            if let uncompiled = first.uncompiled {
                print("the original's traits are not tried, because it does not compile here: \(uncompiled)")
            } else {
                let traits = try await Self.traits(of: first.laid, at: "\(work)/upstream", beside: checkout)
                for name in traits.missing {
                    gaps.append(.init(kind: .run, symbol: name, message: "the fork's manifest declares no trait \(name), which the original's tests ask for"))
                }
                judged += try await tried(subject, checkout, work: work, with: traits)
            }
            for other in judged.dropFirst() {
                let known = Swift.Set(gaps.map(\.place))
                gaps += other.gaps.filter { !known.contains($0.place) }
            }
            let fullest = judged.dropFirst().reduce(first) { $1.count.upstream > $0.count.upstream ? $1 : $0 }
            print("the original's tests ran \(judged.map(\.said).joined(separator: ", and ")); the counts are those \(fullest.said)")
            let accepted = try await Fleet.Application.Fork.accepted(of: subject.repository, at: checkout, inventory: inventory)
            let review = accepted.review(gaps)
            for gap in gaps {
                let test = gap.kind == .test ? " \(gap.symbol):" : ""
                let place = gap.file.map { " \($0):\(gap.line):\(gap.column):" } ?? test
                let listed = review.accepted.contains(gap) ? " (listed in the README)" : ""
                print("\(gap.kind.rawValue)\(gap.round > 0 ? " (build \(gap.round))" : "")\(listed):\(place) \(gap.message)")
            }
            let readme = Fleet.Application.Fork.lines(accepted, stale: review.stale, of: subject)
            let unfinished = try await Fleet.Application.Fork.unfinished(accepted, of: subject, inventory: inventory, tool: "oracle")
            print("the original's tests: \(fullest.tally)")
            let builds = "\(Swift.Set(judged.flatMap(\.aside)).count) test files set aside in \(judged.flatMap(\.builds).count) builds"
            print(
                "rule codes fork oracle: \(repository)@\(revision.prefix(12)) against \(subject.upstream) \(subject.matches): "
                    + "\(builds), \(fullest.count.upstream) upstream tests and "
                    + "\(fullest.count.own) of the fork's own run, \(fullest.failed) failed, \(fullest.shared.count) of them at the upstream's tag too, "
                    + "\(gaps.count) gaps, "
                    + "\(review.unlisted.count) not listed in the README, \(review.stale.count) listed without a gap, \(accepted.faulty.count) not read, "
                    + "\(accepted.unchecked.count) README differences not checked"
            )
            let written = gaps.map { $0.json(of: subject, in: review).serialize() + "\n" }.joined()
            let failed = !review.unlisted.isEmpty || !review.stale.isEmpty || !accepted.faulty.isEmpty || unfinished.failed
            return (written + readme + unfinished.lines, work, failed, judged.flatMap(\.shared))
        }

        func original(of repository: Swift.String, matching version: Swift.String) async -> Fleet::Fleet.Fork.Oracle.Original? {
            let platform = Fleet.Application.Compose.platformName
            do throws(Fleet::Fleet.Error) {
                let json = try await Fleet.Application.Fork.comparison(of: repository, matching: version, at: comparison)
                if let original = Fleet::Fleet.Fork.Oracle.Original(comparison: json, on: platform) { return original }
                print("rule codes fork oracle: census holds no complete list of the original's failing tests on \(platform), so the original's tests run here")
            } catch {
                print("rule codes fork oracle: \(error); the original's tests run here")
            }
            return nil
        }

        static func lay(
            _ checkout: Swift.String,
            with upstream: Swift.String,
            at version: Swift.String,
            clone: Swift.String,
            into package: Swift.String
        ) throws(Fleet::Fleet.Error) -> Laid {
            Fleet.Application.Sweep.remove(package)
            try Fleet.Application.Compose.make(package)
            let theirs = try Self.lay(upstream, at: version, to: clone)
            let ours = try Self.tests(of: checkout)
            let beside = Swift.Set(theirs.map(\.directory).filter { !$0.hasPrefix("Tests/") && $0 != "Tests" })
            let parents = Swift.Set(beside.compactMap { $0.split(separator: "/").dropLast().first.map(Swift.String.init) })
            for folder in beside where !folder.contains("/") {
                try Fleet::Fleet.Composition.link(at: "\(package)/\(folder)", to: "\(clone)/\(folder)")
            }
            for folder in parents.sorted() {
                try Self.lay(folder, of: checkout, replacing: beside, from: clone, into: package)
            }
            let left = Self.left.union(beside).union(parents)
            for entry in try Fleet.Application.Sweep.Graph.entries(of: checkout) where !left.contains(entry) {
                try Self.place(entry, of: checkout, into: package)
            }
            let own = ours.filter { $0.directory.hasPrefix("Tests/") && !theirs.map(\.name).contains($0.name) }.map(\.directory)
            let kept = try Self.lay(tests: "\(clone)/Tests", beside: own, of: checkout, into: "\(package)/Tests")
            try Self.undot(package)
            let originals = theirs.isEmpty ? try Self.tests(of: checkout, in: clone) : theirs.map(\.name)
            return Laid(theirs: originals, ours: ours.map(\.name), own: kept, beside: beside)
        }

        static func lay(
            _ checkout: Swift.String,
            as laid: Laid,
            into package: Swift.String
        ) throws(Fleet::Fleet.Error) -> Laid {
            Fleet.Application.Sweep.remove(package)
            try Fleet.Application.Compose.make(package)
            let tests = Swift.Set(laid.folders.map { folder in Swift.String(folder.prefix { $0 != "/" }) })
            let left = Self.left.union(tests)
            for entry in try Fleet.Application.Sweep.Graph.entries(of: checkout) where !left.contains(entry) {
                try Self.place(entry, of: checkout, into: package)
            }
            for folder in tests.sorted() where File(try Fleet.Application.Compose.path("\(checkout)/\(folder)")).stat.exists {
                try Self.mirror("\(checkout)/\(folder)", at: "\(package)/\(folder)")
            }
            try Self.undot(package)
            return Laid(theirs: laid.theirs, ours: laid.ours, own: [], beside: laid.beside)
        }

        private static func place(
            _ entry: Swift.String,
            of checkout: Swift.String,
            into package: Swift.String
        ) throws(Fleet::Fleet.Error) {
            if entry.hasPrefix("Package"), entry.hasSuffix(".swift") {
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/\(entry)"))
                try Fleet.Application.Compose.write(text, at: "\(package)/\(entry)")
            } else {
                try Fleet::Fleet.Composition.link(at: "\(package)/\(entry)", to: "\(checkout)/\(entry)")
            }
        }

        static func lay(
            _ upstream: Swift.String,
            at version: Swift.String,
            to clone: Swift.String,
            without aside: [Swift.String] = []
        ) throws(Fleet::Fleet.Error) -> [(name: Swift.String, directory: Swift.String)] {
            try Fleet.Application.Fork.clone(upstream, at: version, to: clone)
            let targets = try Self.tests(of: clone)
            for target in targets {
                try Fleet.Application.Compose.write(
                    "// rule codes fork oracle: this file keeps the target when every other file is set aside.\n",
                    at: "\(clone)/\(target.directory)/\(Self.keeper)"
                )
            }
            for file in aside { Fleet.Application.Sweep.remove("\(clone)/\(file)") }
            try Self.undot(clone)
            return targets
        }

        static func undot(_ package: Swift.String) throws(Fleet::Fleet.Error) {
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(package)))
            guard member.manifest.targets.contains(where: { $0.kind == .test && "\($0.name)".contains(".") }) else { return }
            for manifest in member.manifests {
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(package)/\(manifest)"))
                try Fleet.Application.Compose.write(text + Fleet::Fleet.Fork.Oracle.Adopted.undotted, at: "\(package)/\(manifest)")
            }
        }

        static func lay(
            _ folder: Swift.String,
            of checkout: Swift.String,
            replacing tests: Swift.Set<Swift.String>,
            from upstream: Swift.String,
            into package: Swift.String
        ) throws(Fleet::Fleet.Error) {
            try Fleet.Application.Compose.make("\(package)/\(folder)")
            let replaced = Swift.Set(
                tests.filter { $0.hasPrefix("\(folder)/") }.compactMap {
                    $0.dropFirst(folder.count + 1).split(separator: "/").first.map(Swift.String.init)
                }
            )
            for entry in Fleet.Application.Fork.Surface.entries(of: "\(checkout)/\(folder)") where !replaced.contains(entry) {
                try Fleet::Fleet.Composition.link(at: "\(package)/\(folder)/\(entry)", to: "\(checkout)/\(folder)/\(entry)")
            }
            for entry in replaced.sorted() {
                let path = "\(folder)/\(entry)"
                if tests.contains(path) {
                    try Fleet::Fleet.Composition.link(at: "\(package)/\(path)", to: "\(upstream)/\(path)")
                } else {
                    try Self.lay(path, of: checkout, replacing: tests, from: upstream, into: package)
                }
            }
        }

        static func lay(
            tests upstream: Swift.String,
            beside own: [Swift.String],
            of checkout: Swift.String,
            into tests: Swift.String
        ) throws(Fleet::Fleet.Error) -> [Swift.String] {
            try Fleet.Application.Compose.make(tests)
            let theirs = Fleet.Application.Fork.Surface.entries(of: upstream)
            for entry in theirs {
                try Self.share("\(upstream)/\(entry)", at: "\(tests)/\(entry)")
            }
            let kept = own.filter { directory in
                !theirs.contains(Swift.String(directory.dropFirst("Tests/".count)))
            }
            for directory in kept {
                try Fleet::Fleet.Composition.link(
                    at: "\(tests)/\(directory.dropFirst("Tests/".count))",
                    to: "\(checkout)/\(directory)"
                )
            }
            let targets = Swift.Set(kept.map { Swift.String($0.dropFirst("Tests/".count)) })
            try Self.support(tests, from: checkout, besides: targets.union(theirs))
            return kept
        }

        private static func support(
            _ tests: Swift.String,
            from checkout: Swift.String,
            besides held: Swift.Set<Swift.String>
        ) throws(Fleet::Fleet.Error) {
            for entry in Fleet.Application.Fork.Surface.entries(of: "\(checkout)/Tests") where !held.contains(entry) {
                guard try Self.supports("\(checkout)/Tests/\(entry)") else { continue }
                try Self.share("\(checkout)/Tests/\(entry)", at: "\(tests)/\(entry)")
            }
        }

        static func adopt(
            _ names: [Swift.String],
            of checkout: Swift.String,
            into clone: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            let json = try await Fleet.Application.Fork.dumped(checkout)
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(clone)))
                let declared = member.manifest.targets.map { "\($0.name)" }
                let adopted = Fleet::Fleet.Fork.Oracle.Adopted(dump: json, named: names, beside: declared, on: Fleet.Application.Compose.platformName)
                for manifest in member.manifests {
                    let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(clone)/\(manifest)"))
                    try Fleet.Application.Compose.write(text + adopted.text, at: "\(clone)/\(manifest)")
                }
                try Self.undot(clone)
                try Self.support("\(clone)/Tests", from: checkout, besides: Swift.Set(Fleet.Application.Fork.Surface.entries(of: "\(clone)/Tests")))
            }
        }

        private static func mirror(_ source: Swift.String, at destination: Swift.String) throws(Fleet::Fleet.Error) {
            guard File(try Fleet.Application.Compose.path(source)).stat.isDirectory else {
                return try Fleet::Fleet.Composition.link(at: "\(destination)", to: "\(source)")
            }
            try Fleet.Application.Compose.make(destination)
            for entry in try Fleet.Application.Sweep.Graph.entries(of: source) {
                try Self.mirror("\(source)/\(entry)", at: "\(destination)/\(entry)")
            }
        }

        private static func share(
            _ source: Swift.String,
            at destination: Swift.String
        ) throws(Fleet::Fleet.Error) {
            guard try Self.supports(source) else {
                return try Fleet::Fleet.Composition.link(at: "\(destination)", to: "\(source)")
            }
            try Fleet.Application.Compose.make(destination)
            for entry in try Fleet.Application.Sweep.Graph.entries(of: source) {
                try Self.share("\(source)/\(entry)", at: "\(destination)/\(entry)")
            }
        }

        static func compile(
            _ directory: File.Directory,
            at package: Swift.String,
            roots: [Swift.String: Swift.String],
            tests: Swift.Set<Swift.String>,
            options: [Swift.String] = [],
            replacements: Swift.String = "",
            log: Swift.String,
            until end: Swift.ContinuousClock.Instant? = nil
        ) async throws(Fleet::Fleet.Error) -> (gaps: [Fleet::Fleet.Fork.Oracle.Gap], aside: [(file: Swift.String, text: Swift.String)], builds: [Swift.String]) {
            var gaps: [Fleet::Fleet.Fork.Oracle.Gap] = []
            var aside: [(file: Swift.String, text: Swift.String)] = []
            var builds: [Swift.String] = []
            while builds.count < Self.rounds {
                let number = builds.count + 1
                builds.append("\(log)-\(number).log")
                let left = end.map { $0 - .now }
                if let left, left <= .zero { throw .process("the time was up") }
                let build = try await Fleet.Application.Compose()
                    .rerunning(["build", "--build-tests"] + options, in: directory, log: "\(log)-\(number).log", timeout: left)
                Fleet.Application.Fork.tell(build.text)
                switch Fleet::Fleet.Fork.Oracle.Round(output: build.text, status: build.status, roots: roots, tests: tests, number: number) {
                case .compiled:
                    return (gaps, aside, builds)

                case .stopped(let line):
                    throw .process("build \(number) failed outside the upstream's tests: \(line); see \(log)-\(number).log")

                case .aside(let found, let files):
                    print("build \(number): \(found.count) errors, \(files.count) test files set aside")
                    gaps += found
                    let known = Swift.Set(aside.map(\.file))
                    aside += try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                        try Self.set(files, aside: known, at: package, replacements: replacements)
                    }
                }
            }
            throw .process("the tests still do not compile after \(Self.rounds) builds; see \(log)-*.log")
        }

        private static func set(
            _ files: [Swift.String],
            aside known: Swift.Set<Swift.String>,
            at package: Swift.String,
            replacements: Swift.String
        ) throws(Fleet::Fleet.Error) -> [(file: Swift.String, text: Swift.String)] {
            var aside: [(file: Swift.String, text: Swift.String)] = []
            for file in files {
                let place = "\(package)/\(file)"
                let isFirst = !known.contains(file)
                if isFirst { aside.append((file, try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(place)))) }
                if isFirst, !replacements.isEmpty, let text = Fleet.Application.Fork.Surface.text("\(replacements)/\(file)") {
                    try Fleet.Application.Compose.write(text, at: place)
                } else {
                    Fleet.Application.Sweep.remove(place)
                }
            }
            return aside
        }

        static func classes(in directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            var names: [Swift.String] = []
            for file in try Fleet.Application.Fork.Own.paths(of: directory, under: "", ending: [".m", ".mm"]) {
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(directory)/\(file)"))
                names += Fleet::Fleet.Fork.Oracle.Listing.classes(inObjectiveC: text)
            }
            return names
        }

        private static func supports(_ directory: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            guard File(try Fleet.Application.Compose.path(directory)).stat.isDirectory else { return false }
            return try Fleet.Application.Fork.Own.paths(of: directory, under: "", ending: [".swift", ".m", ".mm", ".c", ".cpp"]).isEmpty
        }

        private static func tests(of checkout: Swift.String, in upstream: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(checkout)))
            var names: [Swift.String] = []
            for target in member.manifest.targets where target.kind == .test {
                let directory = target.path?.string ?? "Tests/\(target.name)"
                guard directory == "Tests" || directory.hasPrefix("Tests/") else { continue }
                let parts = target.sources.map { sources in sources.map { "\(directory)/\($0)" } } ?? [directory]
                var held = true
                for part in parts where !File(try Fleet.Application.Compose.path("\(upstream)/\(part)")).stat.exists {
                    held = false
                }
                if held { names.append("\(target.name)") }
            }
            return names
        }

        private static func tests(of checkout: Swift.String) throws(Fleet::Fleet.Error) -> [(name: Swift.String, directory: Swift.String)] {
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(checkout)))
            return member.manifest.targets.filter { $0.kind == .test }.map { target in
                (name: "\(target.name)", directory: target.path?.string ?? "Tests/\(target.name)")
            }
        }
    }
#endif
