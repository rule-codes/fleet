#if Command
    import Fleet_Fanout
    import Async_Fanout
    import Cardinal
    package import Command
    import Console
    import Either
    import Environment
    package import File_System
    import Git
    import Git_Client
    import JSON
    import Kernel
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Fleet_Sweep
    import Thread

    extension Fleet.Application {
        @Memberwise
        package struct Compose: Sendable, Command::Command.`Protocol` {
            package var repositories: [Swift.String] = []
            package var into: Swift.String = "composition"
            package var defaults: Swift.Bool = false
            package var lenient: Swift.Bool = false
            package var untested: [Swift.String] = []
            package var tested: [Swift.String] = []
            package var untraited: [Swift.String] = []
            package var unlaunched: [Swift.String] = []
            package var test: Swift.Bool = false
            package var build: Swift.Bool = false
            package var xcodebuild: Swift.Bool = false
            package var platform: Swift.String = ""
            package var configuration: Swift.String = "debug"
            package var timeout: Swift.Int?
            package var rounds: Swift.Int?
            package var jobs: Swift.Int?
            package var parts: Swift.Int?
            package var loops: Swift.Bool = false
            package var inventory: Swift.String = ""
            package var weighed: Swift.Bool = false
            package var traced: Swift.Bool = false
            package var mirrors: File.Path? = nil
        }
    }

    extension Fleet.Application.Compose {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "compose",
                abstract: "Write one package that builds and tests a list of repositories.",
                discussion: """
                    Each argument is a directory that holds a Package.swift, or the name of a repository in \
                    \(Fleet.organization), which is cloned into <directory>/checkouts unless it is there already. The package \
                    is written into --into (default: composition). In that directory, swift build builds every \
                    target of every repository, its executables too, and swift test runs every test: each repository's tests are one \
                    test target, named "<repository>-composed", so a failing run names its repository, and a \
                    compiler's message carries the path of the checkout. A dependency on a repository of the list \
                    is taken from its checkout; any other dependency is fetched from the address its manifest \
                    states. A repository of \(Fleet.organization) that one of the list takes from its address and that the list \
                    does not name is cloned and added, and named, because a fetched package that names one of the \
                    list by address keeps SwiftPM 6.4 from ever loading the graph; --test stops, with the names, when \
                    a fetched package outside \(Fleet.organization) does so. Every trait a repository declares is on, because a test of a target behind a trait needs \
                    it; one graph has one set of traits for each package, so when a trait of one repository breaks \
                    another, --without-traits <repository> turns on that repository's default traits only, and \
                    --default-traits does so for all. A repository that treats warnings as errors stops the build at its first \
                    module that uses a deprecated name; --deprecations-as-warnings makes such a use a warning in every \
                    repository, so that one build reports every use for rule codes rename. One test target that does not compile \
                    stops every test, so --without-tests <repository> keeps a repository and leaves its tests out; \
                    --with-tests <repository> keeps the tests of the repositories it names only, and with --test \
                    only they get a result. A \
                    repository's executables are built beside the test binary, where a test that starts a helper \
                    program looks for it, and so are its dynamic libraries, for a test that loads one at run time; \
                    --without-executables <repository> leaves both out. \
                    Run it again after a manifest changed or a top-level file was added, and, outside Apple's \
                    platforms, after an XCTest case or test was added: there XCTest finds a case only in a test \
                    target's own sources, so the composition's test target for a repository declares a case for each \
                    XCTest case of the repository and runs its tests from there. Another change to a source file needs \
                    no new run. --test also builds the package and runs each repository's tests \
                    in a run of their own, which starts that repository's own test runner (on macOS its test \
                    bundle), so that every test of the repository runs, whatever module its name begins with: a \
                    suite in an extension of another module's type is named after that type. --build builds the package and runs no \
                    test. Both build in rounds: a repository whose tests do not compile stays \
                    without its tests, and one whose sources do not compile is left out with every repository that \
                    depends on it, and the rest is built again, at most --rounds times. A round whose repositories hold more than \
                    \(Fleet::Fleet.Composition.Stage.most) Swift files is built in stages of at most so many, those that depend on no other \
                    first and a larger repository in one of its own; then the tests of each repository that link more than \
                    \(Fleet::Fleet.Composition.Stage.linked) files, and then the other tests and the executables. Each is a swift build of its own, \
                    whose memory grows with every target it builds (rule-codes/toolchain-issues#160). swift build ends at its first \
                    failing target, so when three rounds have not built, each repository left is built alone, layer by \
                    layer (those that depend on no other first), and only when every repository it depends on built: \
                    each failure is named in one round. --xcodebuild (macOS, with --build) builds instead with one \
                    xcodebuild build-for-testing in <directory>/.xcodebuild, which goes on with every target that does \
                    not depend on a failed one and so names every failure in one build. It gives one result for each repository: its commit, the platform, its \
                    state (green, red, excepted, notbuilt or notrun), its first error and its number of tests. The \
                    results are written as JSON Lines to <directory>/results.jsonl and each run's output to \
                    <directory>/logs, where it arrives while the run goes on. --parts <files> writes no package and prints, as JSON, the parts one \
                    composition of all the repositories is split into so that each fits a machine's memory: each part \
                    tests some repositories of one group of classes (atoms, standards, the rest; a repository's class is \
                    its row's in rule.codes' inventory, fetched from rule.codes or read from --inventory) and holds \
                    every repository they depend on, within a budget of Swift files (or within its first repository's \
                    closure when that alone is larger). Run each part with its members, --with-tests for each tested \
                    repository, and --test. Two repositories that declare one target name cannot both be in the \
                    package: the one folded into the other (the longer of two names where one is the other with a \
                    suffix, else the one whose name begins the target's name, else the later name) is left out with \
                    every repository that depends on it, and named. With --test or --build, a repository that cannot be added leaves out only the repositories of the list that need it, directly or through others: each is notrun, the rest is built and tested, and the one that cannot be added is not named, because it may be private. The exit status is 0 when the package is written and, with --test, every \
                    repository is green or excepted; 1 when one is not; 2 when the package could not be written. A loop is \
                    a set of repositories that reach each other through their dependencies, a dependency that only \
                    tests use included: SwiftPM resolves it, but it has no bottom-up order to tag or build in. Every \
                    run names each loop on standard error; --loops writes no package, names each loop on standard \
                    output with one way round it, and exits 1 when there is one.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.into,
                    name: .long(.literal("into")),
                    placeholder: "directory",
                    help: .init(abstract: "The directory to write the package into (default: composition).")
                )
                Command::Command.Flag(
                    \.defaults,
                    name: .long(.literal("default-traits")),
                    help: .init(abstract: "Turn on each repository's default traits only, not every trait it declares.")
                )
                Command::Command.Flag(
                    \.lenient,
                    name: .long(.literal("deprecations-as-warnings")),
                    help: .init(abstract: "A use of a deprecated name is a warning in every repository, so one build reports every use.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.untested,
                    name: .long(.literal("without-tests")),
                    placeholder: "repository",
                    help: .init(abstract: "Keep this repository in the package and leave its tests out. Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.tested,
                    name: .long(.literal("with-tests")),
                    placeholder: "repository",
                    help: .init(abstract: "Test this repository only, and others that are named so; the rest is built for it. Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.untraited,
                    name: .long(.literal("without-traits")),
                    placeholder: "repository",
                    help: .init(abstract: "Turn on this repository's default traits only. Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.unlaunched,
                    name: .long(.literal("without-executables")),
                    placeholder: "repository",
                    help: .init(abstract: "Keep this repository in the package and leave its executables and dynamic libraries out. Repeat it.")
                )
                Command::Command.Flag(
                    \.test,
                    name: .long(.literal("test")),
                    help: .init(abstract: "Also build the package, run each repository's tests alone, and write one result for each.")
                )
                Command::Command.Flag(
                    \.build,
                    name: .long(.literal("build")),
                    help: .init(abstract: "Also build the package, and write one result for each repository; no test runs.")
                )
                Command::Command.Flag(
                    \.xcodebuild,
                    name: .long(.literal("xcodebuild")),
                    help: .init(abstract: "With --build, on macOS: build with xcodebuild, which goes on past a failing package.")
                )
                Command::Command.Option(
                    \.platform,
                    name: .long(.literal("platform")),
                    placeholder: "name",
                    help: .init(abstract: "With --test or --build, the platform the results name (default: linux, macos or windows).")
                )
                Command::Command.Option(
                    \.configuration,
                    name: .long(.literal("configuration")),
                    placeholder: "debug|release",
                    help: .init(abstract: "With --test or --build, the build configuration (default: debug).")
                )
                Command::Command.Option(
                    \.timeout,
                    name: .long(.literal("test-timeout")),
                    placeholder: "seconds",
                    help: .init(abstract: "With --test, the time one repository's tests may take (default: 1800).")
                )
                Command::Command.Option(
                    \.rounds,
                    name: .long(.literal("rounds")),
                    placeholder: "count",
                    help: .init(abstract: "With --test or --build, the builds it may try, each without what did not compile (default: 16).")
                )
                Command::Command.Option(
                    \.jobs,
                    name: .long(.literal("jobs")),
                    placeholder: "count",
                    help: .init(abstract: "With --test or --build, the compilers swift build runs at once; fewer need less memory (default: swift build's own).")
                )
                Command::Command.Option(
                    \.parts,
                    name: .long(.literal("parts")),
                    placeholder: "files",
                    help: .init(abstract: "Write no package: print the parts the repositories split into, each within this many Swift files.")
                )
                Command::Command.Flag(
                    \.loops,
                    name: .long(.literal("loops")),
                    help: .init(abstract: "Write no package: name every loop in the repositories' dependencies, test dependencies included.")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "file",
                    help: .init(abstract: "With --parts, " + Fleet::Fleet.Inventory.help)
                )
                Command::Command.Flag(
                    \.weighed,
                    name: .long(.literal("weigh")),
                    help: .init(abstract: "With --build, write compile.jsonl into the directory: the compiler's own CPU milliseconds for each module, by repository.")
                )
                Command::Command.Flag(
                    \.traced,
                    name: .long(.literal("trace")),
                    help: .init(abstract: "With --build, write SwiftPM's timeline of each swift build to traces/trace-<number>.events in the directory, in Trace Event Format.")
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.repositories,
                    name: "repositories",
                    placeholder: "repository",
                    arity: .atLeast(1),
                    help: .init(abstract: "A checkout's directory, or the name of a repository in \(Fleet.organization).")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                guard ["debug", "release"].contains(configuration) else {
                    throw .configuration("--configuration is debug or release, not \(configuration)")
                }
                if let timeout, timeout < 1 { throw .configuration("--test-timeout is 1 second or more, not \(timeout)") }
                if let jobs, jobs < 1 { throw .configuration("--jobs is 1 or more, not \(jobs)") }
                guard !(test && build) else { throw .configuration("--test and --build: --test builds already") }
                guard !xcodebuild || build else { throw .configuration("--xcodebuild goes with --build") }
                guard !weighed || (build && !xcodebuild) else { throw .configuration("--weigh goes with --build, without --xcodebuild") }
                guard !traced || (build && !xcodebuild) else { throw .configuration("--trace goes with --build, without --xcodebuild") }
                #if !os(macOS)
                    guard !xcodebuild else { throw .configuration("--xcodebuild needs macOS") }
                #endif
                let failed = try await compose()
                if failed { Process.Exit.normal(1) }
            } catch {
                Console.Output.error("rule codes compose: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private func compose() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let into = into
            let directory = try await Self.blocking { () throws(Fleet::Fleet.Error) in try Self.directory(into) }
            let reading = try await reading(under: directory, leavesOut: build || test)
            let members = reading.members
            let unreadable = reading.unreadable
            let loops = Fleet::Fleet.Composition.loops(among: members)
            if self.loops {
                for loop in loops { print("loop of \(loop.line)") }
                print("\(members.count) packages, \(loops.count) loops")
                return !loops.isEmpty
            }
            for loop in loops {
                Console.Output.error("loop of \(loop.line): it has no bottom-up order\n")
            }
            if let budget = parts {
                let plan = Fleet::Fleet.Composition.Plan(
                    nodes: try await Self.nodes(of: members, in: try await Fleet::Fleet.Inventory.obtain(inventory)),
                    budget: budget,
                    tested: tested.isEmpty ? nil : Swift.Set(tested),
                    prefix: platform.isEmpty ? Self.platformName : platform
                )
                print(plan.json.serialize(layout: .indented, keys: .preserved))
                return false
            }
            let stated = members + unreadable.map(\.member)
            let names = Swift.Set(stated.map { "\($0.name)" })
            let unknown = tested.filter { !names.contains($0) }
            guard unknown.isEmpty else {
                throw .configuration("--with-tests names \(unknown.joined(separator: ", ")), which the list of repositories does not")
            }
            if build {
                let results = try await built(members, unreadable: unreadable, in: directory)
                try Self.record(results, in: directory) { $0.state != .green }
                let failing = results.filter { $0.state.failed }
                print("\(results.count - failing.count) of \(results.count) repositories build; \(failing.count) do not")
                return !failing.isEmpty
            }
            if test {
                let results = try await self.test(members, unreadable: unreadable, in: directory)
                try Self.record(results, in: directory)
                return results.contains { $0.state.failed }
            }
            let composition = try Fleet::Fleet.Composition(
                members,
                traits: defaults ? .defaults : .declared,
                deprecations: lenient ? .warnings : .stated,
                testing: try await Self.testing()
            )
            try await Self.blocking { () throws(Fleet::Fleet.Error) in try composition.write(into: directory) }
            for departure in composition.departures {
                print("left out: \(departure.member): \(departure.detail)")
            }
            for member in composition.members {
                for target in member.omitted {
                    print("left out: the test target \"\(target.name)\" of \(member.name): --without-tests names the repository")
                }
            }
            let tested = composition.members.filter { !$0.tests.isEmpty }.count
            let executables = composition.members.flatMap(\.executables).count
            print("\(directory.path): \(composition.members.count) packages, \(tested) with tests, \(executables) executables")
            print("  cd \(directory.path) && swift build && swift test")
            return false
        }

        func members(under directory: File.Directory) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Member] {
            try await reading(under: directory, leavesOut: false).members
        }

        func reading(under directory: File.Directory, leavesOut: Swift.Bool) async throws(Fleet::Fleet.Error) -> Reading {
            let repositories = repositories
            let checkouts = try await Self.checkouts(of: repositories, under: directory)
            let read = await Self.each(checkouts) { checkout throws(Fleet::Fleet.Error) in try Self.member(at: checkout, under: directory) }
            let members = try read.map { member throws(Fleet::Fleet.Error) in stated(try Self.value(of: member)) }
            return try await close(members, under: directory, leavesOut: leavesOut)
        }

        private static func member(at checkout: File.Directory, under directory: File.Directory) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Composition.Member {
            try .init(checkout: checkout, scratch: scratch(of: checkout, under: directory), cache: manifests(under: directory))
        }

        private func stated(_ member: Fleet::Fleet.Composition.Member) -> Fleet::Fleet.Composition.Member {
            var member = member
            member.tested = Fleet::Fleet.Composition.Member.tested(member.name, without: untested, with: tested)
            member.traited = !untraited.contains("\(member.name)")
            member.forked = Fleet::Fleet.Repository.forked(at: "\(member.checkout.path)")
            member.launched = !unlaunched.contains("\(member.name)")
            return member
        }

        static func each<Item: Sendable, Value: Sendable>(
            _ items: [Item],
            jobs: Cardinal? = nil,
            _ work: @escaping @Sendable (Item) throws(Fleet::Fleet.Error) -> Value
        ) async -> [Swift.Result<Value, Fleet::Fleet.Error>] {
            await (jobs.map(Async.Fanout.init(jobs:)) ?? Async.Fanout()).map(items) { item in
                do throws(Fleet::Fleet.Error) {
                    return .success(try await blocking { () throws(Fleet::Fleet.Error) in try work(item) })
                } catch {
                    return .failure(error)
                }
            }
        }

        static func value<Value>(of result: Swift.Result<Value, Fleet::Fleet.Error>) throws(Fleet::Fleet.Error) -> Value {
            switch result {
            case .success(let value): return value
            case .failure(let error): throw error
            }
        }

        private func close(
            _ given: [Fleet::Fleet.Composition.Member],
            under directory: File.Directory,
            leavesOut: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> Reading {
            var members = given
            var unreadable: [Reading.Unreadable] = []
            for line in Self.originals(among: given) { Console.Output.error("rule codes compose: \(line)\n") }
            while true {
                let absences = Fleet::Fleet.Composition.absences(among: members, organizations: Fleet.organizations)
                guard !absences.isEmpty else { return .init(members: members, unreadable: unreadable) }
                let wanted: [(name: Swift.String, users: Swift.String, address: Swift.String?)] = absences.map { absence in
                    (
                        name: absence.name,
                        users: absence.users.map { "\($0)" }.joined(separator: ", "),
                        address: members.lazy.compactMap { $0.address(of: absence.name, in: Fleet.organizations) }.first
                    )
                }
                let added = await Self.each(wanted, jobs: Self.clones) { entry throws(Fleet::Fleet.Error) in
                    try Fleet::Fleet.Error.naming("cannot add \(entry.name), taken from its address by \(entry.users)", as: Fleet::Fleet.Error.repository) {
                        () throws(Fleet::Fleet.Error) in
                        try Self.member(at: Self.checkout(of: entry.name, at: entry.address, under: directory), under: directory)
                    }
                }
                let needed = members.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1.dependencies) }
                var missing: Swift.Set<Swift.String> = []
                for (entry, result) in zip(wanted, added) {
                    switch result {
                    case .success(let member):
                        members.append(stated(member))
                        print("added: \(entry.name): the list does not name it; taken from its address by \(entry.users)")

                    case .failure(let error):
                        guard leavesOut, needed.contains(entry.name) else { throw error }
                        missing.insert(entry.name)
                    }
                }
                guard !missing.isEmpty else { continue }
                let left = Reading.leaving(missing, among: members)
                for entry in left { print("left out: \(entry.member.name): \(entry.detail)") }
                unreadable += left
                let leaving = Swift.Set(left.map { "\($0.member.name)" })
                members.removeAll { leaving.contains("\($0.name)") }
            }
        }

        static let clones: Cardinal = 8

        static func checkouts(
            of repositories: [Swift.String],
            under directory: File.Directory
        ) async throws(Fleet::Fleet.Error) -> [File.Directory] {
            let read = await each(repositories, jobs: clones) { repository throws(Fleet::Fleet.Error) in try checkout(of: repository, under: directory) }
            var checkouts: [File.Directory] = []
            var stated: [Swift.String: Swift.String] = [:]
            for (repository, result) in zip(repositories, read) {
                let checkout = try value(of: result)
                if let first = stated["\(checkout.path)"] {
                    throw .configuration("\(repository) is given twice: as \(first) and as \(repository), both \(checkout.path)")
                }
                stated["\(checkout.path)"] = repository
                checkouts.append(checkout)
            }
            return checkouts
        }

        static func manifests(under directory: File.Directory) -> File.Directory {
            directory[directory: File.Path.Component(unchecked: "manifests")]
        }

        static func scratch(of checkout: File.Directory, under directory: File.Directory) -> Swift.String {
            let name = "\(checkout.path)".split(separator: "/").suffix(1).joined()
            return "\(directory.path)/scratch/\(name)"
        }

        static func blocking<Value: Sendable>(
            _ work: @escaping @Sendable () throws(Fleet::Fleet.Error) -> Value
        ) async throws(Fleet::Fleet.Error) -> Value {
            do throws(Either<Thread::Thread.Actor.Error, Fleet::Fleet.Error>) {
                return try await Thread::Thread.Actor(executor: Thread::Thread.Executor()).run { _ throws(Fleet::Fleet.Error) in try work() }
            } catch {
                throw refusal(error)
            }
        }

        static func refusal(_ error: Either<Thread::Thread.Actor.Error, Fleet::Fleet.Error>) -> Fleet::Fleet.Error {
            switch error {
            case .left(let error): .process("the thread did not run the work: \(error)")
            case .right(let error): error
            }
        }

        static func directory(_ text: Swift.String) throws(Fleet::Fleet.Error) -> File.Directory {
            let stated = try path(text)
            try make(text)
            return File.Directory(try canonical(stated))
        }

        static func isOriginal(_ checkout: Swift.String, for address: Swift.String?) -> Swift.Bool {
            guard let address, let wanted = Fleet::Fleet.Fork.Closure.Upstream(address), wanted.owner.lowercased() == Fleet.forks else { return false }
            return original(at: checkout) != nil
        }

        static func original(at checkout: Swift.String) -> Fleet::Fleet.Repository.Slug? {
            do {
                let origin = try Fleet::Fleet.Repository.origin(try Git.Client().remote("origin", at: try path(checkout)))
                return origin.owner.lowercased() == Fleet.forks ? nil : origin
            } catch {
                return nil
            }
        }

        static func originals(among members: [Fleet::Fleet.Composition.Member]) -> [Swift.String] {
            var users: [Swift.String: [Swift.String]] = [:]
            for member in members {
                for name in member.remotes(in: Fleet.forks) { users[name, default: []].append("\(member.name)") }
            }
            return members.compactMap { member in
                guard let users = users["\(member.name)"], let original = original(at: "\(member.checkout.path)") else { return nil }
                return "\(member.name): \(member.checkout.path) is a checkout of \(original), and \(users.sorted().joined(separator: ", ")) "
                    + "takes \(Fleet.forks)/\(member.name): one graph holds one of the two; give the fork's checkout"
            }
        }

        static func checkout(
            of repository: Swift.String,
            at address: Swift.String? = nil,
            under directory: File.Directory
        ) throws(Fleet::Fleet.Error)
            -> File.Directory
        {
            let stated = try path(repository)
            if File(stated).stat.isDirectory, !isOriginal(repository, for: address) {
                return File.Directory(try Fleet.Application.Rename.resolved(repository))
            }
            guard !repository.contains("/"), !repository.hasPrefix(".") else {
                throw .configuration("\(repository) is neither a directory nor the name of a repository")
            }
            let name = "\(directory.path)/checkouts/\(repository)"
            let clone = try path(name)
            if isOriginal(name, for: address) { Fleet.Application.Sweep.remove(name) }
            if File(clone).stat.isDirectory { return File.Directory(try Fleet.Application.Rename.resolved(name)) }
            let address = address ?? "https://github.com/\(Fleet.organization)/\(repository)"
            try Fleet::Fleet.Error.naming("cannot clone \(address)", as: Fleet::Fleet.Error.repository) { () throws(Git.Client.Error) in
                try Git.Client().clone(address, depth: 1 as Cardinal, to: clone)
            }
            return File.Directory(try Fleet.Application.Rename.resolved(name))
        }

        package static func path(_ text: Swift.String) throws(Fleet::Fleet.Error) -> File.Path {
            try Fleet::Fleet.Error.naming("\(text) is not a path") { () throws(File.Path.Error) in try File.Path(text) }
        }

        static func canonical(_ path: File.Path) throws(Fleet::Fleet.Error) -> File.Path {
            try Fleet::Fleet.Error.naming("cannot resolve \(path)") { () throws(File.System.Canonical.Error) in try File.System.Canonical.resolve(path) }
        }
    }

    extension Fleet.Application.Compose {
        static func nodes(
            of members: [Fleet::Fleet.Composition.Member],
            in inventory: Fleet::Fleet.Inventory
        ) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Plan.Node] {
            let names = Swift.Set(members.map { "\($0.name)" })
            let counted = await each(members) { member throws(Fleet::Fleet.Error) in
                try Fleet.Application.Sweep.Graph.swiftFiles(in: "\(member.checkout.path)")
            }
            var nodes: [Fleet::Fleet.Composition.Plan.Node] = []
            for (member, files) in zip(members, counted) {
                nodes.append(
                    .init(
                        name: "\(member.name)",
                        kind: inventory["\(Fleet.organization)/\(member.name)"]?.kind.flatMap(Fleet::Fleet.Kind.init(name:)),
                        files: try value(of: files),
                        dependencies: member.dependencies.filter(names.contains).sorted()
                    )
                )
            }
            return nodes
        }
    }

    extension Fleet.Application.Compose {
        static var platformName: Swift.String {
            #if os(Linux)
                "linux"
            #elseif os(macOS)
                "macos"
            #elseif os(Windows)
                "windows"
            #else
                "unknown"
            #endif
        }

        func test(
            _ members: [Fleet::Fleet.Composition.Member],
            unreadable: [Reading.Unreadable] = [],
            in directory: File.Directory
        ) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Result] {
            let logs = try Self.logs(in: directory)
            let platform = platform.isEmpty ? Self.platformName : platform
            var results: [Swift.String: Fleet::Fleet.Composition.Result] = [:]
            func say(_ member: Fleet::Fleet.Composition.Member, _ state: Fleet::Fleet.Composition.Result.State, _ detail: Swift.String, tests: Swift.Int? = nil) {
                guard results["\(member.name)"] == nil, tested.isEmpty || tested.contains("\(member.name)") else { return }
                results["\(member.name)"] = .init(
                    name: member.name,
                    sha: Self.sha(of: member),
                    platform: platform,
                    state: state,
                    detail: detail,
                    tests: tests
                )
            }
            func ordered() -> [Fleet::Fleet.Composition.Result] {
                results.values.sorted { "\($0.name)" < "\($1.name)" }
            }
            for entry in unreadable { say(entry.member, .notrun, entry.detail) }
            let outcome = try await building(members, in: directory, logs: logs)
            let named = Self.named(members)
            for verdict in outcome.verdicts { named[verdict.member].map { say($0, verdict.state, verdict.detail) } }
            guard let composition = outcome.composition else { return ordered() }
            let seconds = timeout ?? 1800
            for member in composition.members where results["\(member.name)"] == nil {
                guard member.tested else {
                    say(member, .excepted, "--without-tests leaves its tests out")
                    continue
                }
                guard !composition.modules(of: member).isEmpty else {
                    say(member, .green, "it builds; it has no tests")
                    continue
                }
                let run = try await tests(of: member.suite, in: directory, log: "\(logs)/test-\(member.name).log", seconds: seconds)
                let count = Fleet::Fleet.Composition.Log.tests(in: run.text)
                switch run.status {
                case .exited(let code) where Fleet::Fleet.Composition.Log.passed(exit: code, run.text):
                    say(member, .green, Fleet::Fleet.Composition.Log.note("its tests pass", run.text), tests: count)

                case .signaled(signal: 9):
                    say(member, .red, "its tests did not end within \(seconds) s", tests: count)

                default:
                    let failure =
                        Fleet::Fleet.Sweep.Reason(log: run.text).text ?? Fleet::Fleet.Composition.Log.failure(in: run.text)
                        ?? "the test runner ended with \(run.status): \(Fleet::Fleet.Composition.Log.unexplained(in: run.text))"
                    say(member, .red, "a test fails: \(failure)", tests: count)
                }
            }
            return ordered()
        }

        func built(
            _ members: [Fleet::Fleet.Composition.Member],
            unreadable: [Reading.Unreadable] = [],
            in directory: File.Directory
        ) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Result] {
            let logs = try Self.logs(in: directory)
            let platform = platform.isEmpty ? Self.platformName : platform
            let outcome = try await building(members, in: directory, logs: logs)
            var results: [Fleet::Fleet.Composition.Result] = []
            let verdicts = outcome.verdicts.reduce(into: [:]) { $0[$1.member] = $1 }
            for member in members where tested.isEmpty || tested.contains("\(member.name)") {
                let verdict = verdicts[member.name]
                results.append(
                    .init(
                        name: member.name,
                        sha: Self.sha(of: member),
                        platform: platform,
                        state: verdict?.state ?? .green,
                        detail: verdict?.detail ?? "it builds; its tests were not run"
                    )
                )
            }
            if weighed, let composition = outcome.composition {
                let weights = outcome.weights.reduce(into: [:]) { $0[$1.module] = $1 }
                let lines = composition.members.map { member in
                    let modules = composition.weights(of: member, among: weights).map { weight in
                        JSON.object([("module", .string(weight.module)), ("milliseconds", .number(weight.milliseconds))])
                    }
                    return JSON.object([("name", .string("\(member.name)")), ("modules", .array(modules))]).serialize() + "\n"
                }
                try Self.write(lines.joined(), at: "\(directory.path)/compile.jsonl")
            }
            if let composition = outcome.composition {
                try Self.write(Self.declared(tests: composition), at: "\(directory.path)/tests.jsonl")
            }
            let crashes = outcome.crashes.sorted { $0.key < $1.key }.map { crash in
                JSON.object([("name", .string(crash.key)), ("detail", .string(crash.value))]).serialize() + "\n"
            }
            try Self.write(crashes.joined(), at: "\(directory.path)/crashes.jsonl")
            for entry in unreadable where tested.isEmpty || tested.contains("\(entry.member.name)") {
                results.append(
                    .init(
                        name: entry.member.name,
                        sha: Self.sha(of: entry.member),
                        platform: platform,
                        state: .notrun,
                        detail: entry.detail
                    )
                )
            }
            print("built in \(outcome.runs) runs of the build tool")
            return results.sorted { "\($0.name)" < "\($1.name)" }
        }

        static func declared(tests composition: Fleet::Fleet.Composition) -> Swift.String {
            composition.members.map { member in
                let modules = composition.modules(of: member).map { JSON.string($0) }
                return JSON.object([("name", .string("\(member.name)")), ("modules", .array(modules))]).serialize() + "\n"
            }
            .joined()
        }

        static func logs(in directory: File.Directory) throws(Fleet::Fleet.Error) -> Swift.String {
            let logs = "\(directory.path)/logs"
            let earlier = try path(logs)
            if File.System.Stat.exists(at: earlier) {
                try Fleet::Fleet.Error.naming("cannot remove the logs of an earlier run, \(logs)") { () throws(File.System.Delete.Error) in
                    try File.System.Delete.delete(at: earlier, contents: .deleted)
                }
            }
            try make(logs)
            return logs
        }

        func tests(
            of suite: Package.Target.Name,
            in directory: File.Directory,
            log: Swift.String,
            seconds: Swift.Int
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            #if os(macOS)
                let bundle = bundle(of: "\(suite)", in: directory)
                if File(try Self.path(bundle)).stat.isDirectory {
                    return try await run(
                        ["/usr/bin/xcrun", "xctest", bundle],
                        shown: "xcrun xctest \(bundle)",
                        in: directory,
                        log: log,
                        timeout: .seconds(seconds)
                    )
                }
            #endif
            guard let runner = try runner(of: suite, in: directory) else {
                let text = "rule: error: the build wrote no test runner of \(suite)\n"
                try Self.write(text, at: log)
                return (.exited(code: 1), text)
            }
            let started = Swift.ContinuousClock.now
            let xctest = try await run([runner], shown: runner, in: directory, log: "\(log).xctest", timeout: .seconds(seconds))
            if case .signaled = xctest.status {
                try Self.write(xctest.text, at: log)
                return xctest
            }
            let spent = Swift.Int(started.duration(to: .now).components.seconds)
            let testing = try await run(
                [runner, "--testing-library", "swift-testing"],
                shown: "\(runner) --testing-library swift-testing",
                in: directory,
                log: log,
                timeout: .seconds(Swift.max(1, seconds.subtractingReportingOverflow(spent).partialValue))
            )
            let text = xctest.text + testing.text
            try Self.write(text, at: log)
            switch testing.status {
            case .exited(code: 0), .exited(code: 69): return (xctest.status, text)
            default: return (testing.status, text)
            }
        }

        private func runner(of suite: Package.Target.Name, in directory: File.Directory) throws(Fleet::Fleet.Error) -> Swift.String? {
            let products = "\(directory.path)/.build/out/Products"
            guard File.System.Stat.exists(at: try Self.path(products)) else { return nil }
            #if os(Windows)
                let name = "\(suite)-test-runner.exe"
            #else
                let name = "\(suite)-test-runner"
            #endif
            for folder in try Fleet.Application.Sweep.Graph.entries(of: products).sorted() where folder.lowercased().hasPrefix(configuration) {
                let runner = "\(products)/\(folder)/\(name)"
                if File.System.Stat.exists(at: try Self.path(runner)) { return runner }
            }
            return nil
        }

        func listed(
            by suite: Swift.String,
            in directory: File.Directory,
            log: Swift.String,
            timeout: Swift.Duration,
            silence: Swift.Duration? = nil
        ) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            guard let program = try await lister(of: suite, in: directory, timeout: timeout) else { return [] }
            let listing = try await run(
                program,
                shown: "\(suite) --list-tests",
                in: directory,
                log: log,
                timeout: timeout,
                silence: silence
            )
            guard listing.status == .exited(code: 0) else { return [] }
            return listing.text.split(separator: "\n").map(Swift.String.init).filter { $0.contains("/") }
        }

        private func lister(of suite: Swift.String, in directory: File.Directory, timeout: Swift.Duration) async throws(Fleet::Fleet.Error) -> [Swift.String]? {
            #if os(macOS)
                let binary = "\(bundle(of: suite, in: directory))/Contents/MacOS/\(suite)"
                if File.System.Stat.exists(at: try Self.path(binary)) {
                    let end = Swift.ContinuousClock.now.advanced(by: timeout)
                    let found = try await Fleet.Application.Sweep.step(["xcrun", "-f", "swift"], until: end)
                    guard found.code == 0, let swift = found.out.split(separator: "\n").first, swift.hasSuffix("/bin/swift") else {
                        throw .process("xcrun names no swift: \(found.err.prefix(400))")
                    }
                    let helper = "\(swift.dropLast("/bin/swift".count))/libexec/swift/pm/swiftpm-testing-helper"
                    let variables = try await Fleet.Application.Fork.frameworks(until: end)
                    return ["/usr/bin/env"] + variables
                        + [helper, "--test-bundle-path", binary, "--list-tests", binary, "--testing-library", "swift-testing"]
                }
            #endif
            guard let runner = try runner(of: .init(_unchecked: suite), in: directory) else { return nil }
            return [runner, "--testing-library", "swift-testing", "--list-tests"]
        }

        #if os(macOS)
            private func bundle(of suite: Swift.String, in directory: File.Directory) -> Swift.String {
                let products = configuration == "release" ? "Release" : "Debug"
                return "\(directory.path)/.build/out/Products/\(products)/\(suite).xctest"
            }
        #endif

        var configurationArguments: [Swift.String] {
            configuration == "release" ? ["-c", "release", "-Xswiftc", "-enable-testing"] : ["-c", configuration]
        }

        var jobsArguments: [Swift.String] { jobs.map { ["--jobs", "\($0)"] } ?? [] }

        static func record(
            _ results: [Fleet::Fleet.Composition.Result],
            in directory: File.Directory,
            shown: (Fleet::Fleet.Composition.Result) -> Swift.Bool = { _ in true }
        ) throws(Fleet::Fleet.Error) {
            var lines = ""
            for result in results {
                lines += try result.written().serialize() + "\n"
                guard shown(result) else { continue }
                let tests = result.tests.map { ", \($0) tests" } ?? ""
                print("\(result.name): \(result.state.rawValue)\(tests): \(result.detail)")
            }
            try write(lines, at: "\(directory.path)/results.jsonl")
        }

        static func refuse(
            fetched directory: File.Directory,
            naming members: [Fleet::Fleet.Composition.Member]
        ) throws(Fleet::Fleet.Error) {
            let root = "\(directory.path)/.build/checkouts"
            guard File(try path(root)).stat.isDirectory else { return }
            let names = Swift.Set(members.map { "\($0.name)" })
            var found: [Swift.String] = []
            for name in try Fleet.Application.Sweep.Graph.entries(of: root) {
                let manifest = try path("\(root)/\(name)/Package.swift")
                guard File.System.Stat.exists(at: manifest) else { continue }
                let named = Fleet::Fleet.Composition.repositories(
                    of: Fleet.organizations,
                    namedIn: try Fleet::Fleet.Composition.text(at: manifest)
                ).intersection(names)
                if !named.isEmpty { found.append("\(name) (names \(named.sorted().joined(separator: ", ")))") }
            }
            guard found.isEmpty else {
                throw .configuration(
                    "a fetched package names a repository of the list by address, so the graph would not load: "
                        + found.sorted().joined(separator: "; ") + ". Add it to the list, or take it out of what depends on it"
                )
            }
        }

        func swift(
            _ arguments: [Swift.String],
            in directory: File.Directory,
            log: Swift.String,
            timeout: Swift.Duration? = nil,
            silence: Swift.Duration? = nil,
            watching: Swift.String = ""
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            #if os(Windows)
                let prefix = [Package.Manager.launcher, "/c", "swift"]
            #else
                let prefix = [Package.Manager.launcher, "swift"]
            #endif
            return try await run(
                prefix + arguments,
                shown: "swift \(arguments.joined(separator: " "))",
                in: directory,
                log: log,
                timeout: timeout,
                silence: silence,
                watching: watching
            )
        }

        func rerunning(
            _ arguments: [Swift.String],
            in directory: File.Directory,
            log: Swift.String,
            timeout: Swift.Duration? = nil
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            var ended = try await swift(arguments, in: directory, log: log, timeout: timeout)
            for crash in 1...2 where Fleet.Application.Sweep.Package.Run.crashed(ended.status) {
                let kept = "\(log).crashed-\(crash)"
                try Self.write("\(ended.text)\n\(ended.status)\n", at: kept)
                print("the build tool crashed with \(ended.status) (rule-codes/toolchain-issues#129); once more, the crashed run is in \(kept)")
                ended = try await swift(arguments, in: directory, log: log, timeout: timeout)
            }
            return ended
        }

        func run(
            _ program: [Swift.String],
            shown: Swift.String,
            in directory: File.Directory,
            log: Swift.String,
            timeout: Swift.Duration? = nil,
            silence: Swift.Duration? = nil,
            watching: Swift.String = ""
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            let path = directory.path
            let command = "$ \(shown)\n"
            let environment = environment
            #if os(Windows)
                let output = try await Self.blocking { () throws(Fleet::Fleet.Error) -> Process.Output in
                    do throws(Process.Error) {
                        return try Process.Spawn.run(
                            .init(
                                executable: program[0],
                                arguments: [Swift.String](program.dropFirst()),
                                environment: environment,
                                stdout: .pipe,
                                stderr: .pipe,
                                directory: path,
                                timeout: timeout
                            )
                        )
                    } catch {
                        throw .process("cannot run \(shown): \(error)")
                    }
                }
                let text =
                    Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self)
                    + Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self)
                try Self.write("\(command)\(text)\n\(output.status)\n", at: log)
                return (output.status, text)
            #else
                let program = Self.unnested + program
                let total = timeout.map { "\($0.whole)" } ?? "0"
                let arguments =
                    if let silence {
                        ["-c", Self.watchdog, log, "\(silence.whole)", total, watching] + program
                    } else if timeout != nil {
                        ["-c", Self.limited, log, total] + program
                    } else {
                        ["-c", "exec \"$@\" >> \"$0\" 2>&1", log] + program
                    }
                let limit: Swift.Duration? = timeout.map { .seconds(Swift.min($0.whole, 1_000_000_000) + 60) }
                let spawned = Process.Spawn.Configuration(
                    executable: "/bin/sh",
                    arguments: arguments,
                    environment: environment,
                    directory: path,
                    timeout: limit,
                    grace: .zero
                )
                let (status, written) = try await Self.blocking { () throws(Fleet::Fleet.Error) -> (Process.Status, Swift.String) in
                    try Fleet.Application.again { () throws(Fleet::Fleet.Error) -> (status: Process.Status, said: Swift.String) in
                        try Self.logged(spawned, shown: shown, after: command, in: log)
                    } ended: { (run: (status: Process.Status, said: Swift.String)) throws(Fleet::Fleet.Error) -> (status: Process.Status, said: Swift.String) in
                        run
                    }
                }
                let text = Swift.String(written.dropFirst(command.count))
                try Self.write("\(written)\n\(status)\n", at: log)
                return (status, text)
            #endif
        }

        private static func logged(
            _ spawned: Process.Spawn.Configuration,
            shown: Swift.String,
            after command: Swift.String,
            in log: Swift.String
        ) throws(Fleet::Fleet.Error) -> (status: Process.Status, said: Swift.String) {
            try Self.write(command, at: log)
            let status: Process.Status
            do throws(Process.Error) {
                status = try Process.Spawn.run(spawned).status
            } catch {
                throw .process("cannot run \(shown): \(error)")
            }
            return (status, try Fleet::Fleet.Composition.text(at: try Self.path(log)))
        }

        private var environment: [Swift.String: Swift.String]? {
            mirrors.map { Fleet.Application.Sweep.Pinned.environment(naming: $0) }
        }

        static let silent = "rule: no output for "

        static let expired = "rule: time limit of "

        static func running(of log: Swift.String) -> Swift.String { "\(log).running" }

        static let unnested = ["/usr/bin/env", "-u", "_", "-u", "SHLVL"]

        static let below = """
            below() {
              if [ -r /proc/self/stat ]; then
                for f in /proc/[0-9]*/stat; do
                  l=; read -r l 2>/dev/null < "$f"; [ -n "$l" ] || continue
                  i=${f%/stat}; l=${l##*") "}; l=${l#? }; echo "${i#/proc/} ${l%% *}"
                done
              else ps -A -o pid=,ppid=; fi |
                awk -v root="$p" '{ up[$1] = $2 }
                  END { for (q in up) { a = up[q]; for (n = 0; n < 64 && a > 1; n++) { if (a == root) { print q; break }; a = up[a] } } }'
            }
            """

        static let limited = "exec >> \"$0\" 2>&1\n\(Fleet.Application.Sweep.limited(ending: "kill -KILL $$"))"

        static let watchdog = """
            s=$1; t=$2; w=$3; shift 3
            if command -v setsid > /dev/null; then setsid "$@" >> "$0" 2>&1 & else set -m; "$@" >> "$0" 2>&1 & set +m; fi
            p=$!
            \(Self.below)
            commands() {
              for q in $d; do
                if [ -r "/proc/$q/cmdline" ]; then tr '\\0' ' ' < "/proc/$q/cmdline"; else ps -ww -o command= -p "$q"; fi
                echo
              done 2>/dev/null
            }
            streams() {
              commands | sed -n 's|.* --event-stream-output-path \\(.*/swiftpm-test-output-[^/]*\\)/event-stream-.*|\\1|p' | sort -u
            }
            record() {
              commands > "$0.running"
              [ -n "$w" ] && [ ! -s "$w" ] || return 0
              f=$(streams); [ -n "$f" ] || return 0
              printf '%s\\n' "$f" | while IFS= read -r g; do
                for e in "$g"/event-stream-*.jsonl; do cat "$e"; echo; done
              done > "$w" 2>/dev/null
            }
            stop() { kill -"$1" -"$p" 2>/dev/null; for q in $d; do kill -"$1" "$q" 2>/dev/null; done; }
            trap 'd=$(below); stop KILL; exit 143' TERM INT HUP
            began=$(date +%s); seen=$(ls -lR "$0" ${w:+"$w"} 2>/dev/null | cksum); told=; quiet=0; all=0; tick=0
            while kill -0 "$p" 2>/dev/null; do
              sleep 1; all=$((all + 1)); tick=$((tick + 1)); past=$(($(date +%s) - began))
              [ "$past" -le "$all" ] || all=$past
              if [ "$t" -gt 0 ] && [ "$all" -ge "$t" ]; then
                printf '\\n%s%s s reached\\n' "rule: time limit of " "$t" >> "$0"
                d=$(below); record; stop KILL; kill -KILL $$
              fi
              [ "$tick" -lt 2 ] && continue
              tick=0
              now=$(ls -lR "$0" ${w:+"$w"} 2>/dev/null | cksum)
              if [ "$now" != "$seen" ]; then seen=$now; quiet=0; else
                more=
                if [ -n "$w" ]; then
                  d=$(below); more=$(streams | while IFS= read -r g; do ls -l "$g"; done 2>/dev/null | cksum)
                fi
                if [ "$more" = "$told" ]; then quiet=$((quiet + 2)); else told=$more; quiet=0; fi
              fi
              if [ "$quiet" -ge "$s" ]; then
                printf '\\n%s%s s\\n' "rule: no output for " "$quiet" >> "$0"
                d=$(below); record; stop TERM; sleep 5; stop KILL
                kill -KILL $$
              fi
            done
            wait "$p"
            """

        static func sha(of member: Fleet::Fleet.Composition.Member) -> Git::Git.Object.ID? {
            do throws(Git.Client.Error) {
                return try Git.Client().head(at: member.checkout.path)
            } catch {
                return nil
            }
        }

        package static func make(_ text: Swift.String) throws(Fleet::Fleet.Error) {
            let directory = File.Directory(try path(text))
            try Fleet::Fleet.Error.naming("cannot create \(text)") { () throws(File.System.Create.Directory.Error) in try directory.create.recursive() }
        }

        package static func write(_ text: Swift.String, at file: Swift.String) throws(Fleet::Fleet.Error) {
            let target = File(try path(file))
            try Fleet::Fleet.Error.naming("cannot write \(file)") { () throws(File.System.Write.Atomic.Error) in try target.write.atomic(text) }
        }
    }
#endif
