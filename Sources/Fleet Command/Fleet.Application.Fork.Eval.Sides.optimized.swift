#if Command
    import Async_Fanout
    import File_System
    import Fleet
    import Fleet_Fanout
    import Fleet_Composition
    import Fleet_Fork
    internal import Package

    extension Fleet.Application.Fork.Eval.Sides {
        typealias Runner = Fleet.Application.Fork.Eval.Runner
        typealias Suite = Fleet::Fleet.Fork.Eval.Suite

        static let optimized = ["-c", "release", "-Xswiftc", "-enable-testing"]

        func tests(_ subject: Fleet::Fleet.Fork.Oracle.Subject, _ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            let name = Fleet.Application.Fork.Eval.name(of: subject.upstream)
            let package = "\(work)/tests/fork/\(name)"
            let clone = "\(work)/tests/original/\(name)"
            let checkout = fork
            let laid = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                try Fleet.Application.Fork.Oracle.lay(checkout, with: subject.upstream, at: subject.matches, clone: clone, into: package)
            }
            let compiled = try await Fleet.Application.Fork.Oracle.compile(
                File.Directory(try Fleet.Application.Compose.path(package)),
                at: package,
                roots: laid.roots(package: package, checkout: checkout, clone: clone),
                tests: laid.folders,
                options: Self.optimized,
                log: "\(work)/fork-tests",
                until: counter.end
            )
            try await build(subject, at: clone, without: compiled.aside.map(\.file), tests: laid.folders, until: counter.end)
            let before = try await Runner(package: clone, side: "original", counter)
            let after = try await Runner(package: package, side: "fork", counter)
            let modules = Swift.Set(laid.theirs.map { Package::Package.Module(of: $0).name })
            let suites = before.suites.filter { modules.contains($0.runner) && after.suites.contains($0) }
            guard !suites.isEmpty else { throw .process("the two sides share no test suite") }
            let floors = await Self.floors(of: suites, before, after, counter)
            let labels = Suite.labels(suites)
            let labelled = suites.compactMap { suite in labels[suite].map { (label: $0, suite: suite) } }
            func counted(_ chosen: [(label: Swift.String, suite: Suite)]) async -> [Found.Pair] {
                await Async.Fanout().map(chosen) { label, suite in
                    (
                        label, await before.count(suite, less: floors["original \(suite.floor)"], counter),
                        await after.count(suite, less: floors["fork \(suite.floor)"], counter)
                    )
                }
            }
            var found = Found(await counted(labelled))
            await found.recount(reached: reached) { named in await counted(labelled.filter { named.contains($0.label) }) }
            return found
        }

        func build(
            _ subject: Fleet::Fleet.Fork.Oracle.Subject,
            at clone: Swift.String,
            without aside: [Swift.String],
            tests: Swift.Set<Swift.String>,
            until end: Swift.ContinuousClock.Instant? = nil
        ) async throws(Fleet::Fleet.Error) {
            func compile(log: Swift.String) async throws(Fleet::Fleet.Error) {
                _ = try await Fleet.Application.Fork.Oracle.compile(
                    File.Directory(try Fleet.Application.Compose.path(clone)),
                    at: clone,
                    roots: [clone: ""],
                    tests: tests,
                    options: Self.optimized,
                    log: log,
                    until: end
                )
            }
            func lay() async throws(Fleet::Fleet.Error) {
                _ = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                    try Fleet.Application.Fork.Oracle.lay(subject.upstream, at: subject.matches, to: clone, without: aside)
                }
            }
            try await lay()
            var pins = try Fleet.Application.Fork.Pins(of: clone)
            do throws(Fleet::Fleet.Error) {
                try await compile(log: "\(work)/original-tests")
            } catch {
                guard pins == .kept else { throw error }
                try await lay()
                pins.remove(from: clone, after: "\(error)")
                try await compile(log: "\(work)/original-unpinned-tests")
            }
        }

        private static func floors(
            of suites: [Suite],
            _ before: Runner,
            _ after: Runner,
            _ counter: Counter
        ) async -> [Swift.String: Fleet::Fleet.Fork.Eval.Amounts] {
            var floors: [Swift.String: Fleet::Fleet.Fork.Eval.Amounts] = [:]
            for suite in suites where floors["original \(suite.floor)"] == nil {
                for runner in [before, after] { floors["\(runner.side) \(suite.floor)"] = await runner.floor(of: suite, counter) }
            }
            return floors
        }
    }
#endif
