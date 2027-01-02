#if Command
    import Async_Fanout
    import JSON
    import File_System
    import Fleet
    import Fleet_Fanout
    import Fleet_Composition
    import Benchmark
    import Benchmark_Suite
    import Fleet_Fork
    internal import Package

    extension Fleet.Application.Fork.Eval.Sides {
        typealias Counter = Fleet.Application.Fork.Eval.Counter
        typealias Found = Fleet.Application.Fork.Eval.Found
        typealias Reached = Fleet::Fleet.Fork.Eval.Reached
        typealias Harness = Fleet::Fleet.Fork.Eval.Harness

        func benchmarks(_ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            let folders = Self.folders(of: original)
            guard !folders.isEmpty else { return Found(absent: "the original has no benchmarks that this command can run") }
            for top in Swift.Set(folders.compactMap { $0.split(separator: "/").first.map(Swift.String.init) }) {
                try await Fleet.Application.Conformances.copy("\(original)/\(top)", to: "\(fork)/\(top)", build: ".build")
            }
            for side in [original, fork] { try Self.raise(side) }
            return try await measured(folders, counter, reached: reached)
        }

        func package(_ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            if Fleet.CI.Command.text(atPath: "\(fork)/Benchmarks/Package.swift") == nil { return try await input(counter, reached: reached) }
            guard Fleet.CI.Command.text(atPath: "\(original)/Benchmarks/Package.swift") == nil else {
                return Found(absent: "the original has a package in Benchmarks too, and its benchmarks gave no measure")
            }
            try await Fleet.Application.Conformances.copy("\(fork)/Benchmarks", to: "\(original)/Benchmarks", build: ".build")
            return try await measured(["Benchmarks"], counter, reached: reached)
        }

        private func measured(_ folders: [Swift.String], _ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            var found = Found()
            for folder in folders {
                let below = folder.isEmpty ? "" : "/\(folder)"
                guard let manifest = Fleet.CI.Command.text(atPath: "\(original)\(below)/Package.swift"), let (harness, targets) = Harness.found(in: manifest) else { continue }
                do throws(Fleet::Fleet.Error) {
                    for side in [original, fork] { Fleet.Application.Sweep.remove("\(side)\(below)/Package.resolved") }
                    if !below.isEmpty {
                        try Self.swap(fork + below, swaps, mirroring: try await graph(counter))
                        try await raise(below, counter)
                    }
                    switch harness {
                    case .benchmark: found.add(try await timed(below, counter, reached: reached))
                    case .collections: found.add(try await tasks(below, targets, counter, reached: reached))
                    case .plain: found.add(try await executables(below, targets, counter, reached: reached))
                    }
                } catch {
                    found.unmeasured.append(.init(suite: folder.isEmpty ? targets.joined(separator: ", ") : folder, reason: "\(error)"))
                }
            }
            return found
        }

        private func graph(_ counter: Counter) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Fork.Eval.Swap] {
            _ = try await counter.run(["swift", "package", "resolve"], in: fork)
            guard let text = Fleet.CI.Command.text(atPath: "\(fork)/Package.resolved") else { return [] }
            guard let resolved = Fleet.Application.Sweep.Start.parsed(text) else { throw .process("the fork's Package.resolved is not JSON") }
            return Fleet::Fleet.Fork.Eval.Swap.taken(by: resolved) { inventory[$0]?.upstream }
        }

        static func folders(of original: Swift.String) -> [Swift.String] {
            packages(of: original).filter { folder in
                Fleet.CI.Command.text(atPath: "\(original)\(folder.isEmpty ? "" : "/\(folder)")/Package.swift").flatMap(Harness.found) != nil
            }
        }

        static func packages(of original: Swift.String) -> [Swift.String] {
            var folders = [""]
            let named = Fleet.Application.Fork.Surface.entries(of: original).filter { $0.lowercased().contains("benchmark") }
            var next = named[...]
            while let folder = next.popFirst() {
                let path = "\(original)/\(folder)"
                if Fleet.CI.Command.text(atPath: "\(path)/Package.swift") != nil { folders.append(folder) }
                guard folder.split(separator: "/").count < 3 else { continue }
                next += Fleet.Application.Fork.Surface.entries(of: path).filter { !$0.hasPrefix(".") && !$0.contains(".") }.map { "\(folder)/\($0)" }
            }
            return folders
        }

        static func raise(_ side: Swift.String) throws(Fleet::Fleet.Error) {
            for folder in packages(of: side) where !folder.isEmpty {
                let path = "\(side)/\(folder)/Package.swift"
                if let manifest = Fleet.CI.Command.text(atPath: path) { try Fleet.Application.Compose.write(Harness.raised(manifest), at: path) }
            }
        }

        private func raise(_ below: Swift.String, _ counter: Counter) async throws(Fleet::Fleet.Error) {
            for side in [fork, original] { _ = try await counter.run(["swift", "package", "resolve"], in: side + below) }
            let checkouts = "\(fork)\(below)/.build/checkouts"
            var manifests: [Swift.String: Swift.String] = [:]
            for name in Fleet.Application.Fork.Surface.entries(of: checkouts) {
                manifests[name] = Fleet.CI.Command.text(atPath: "\(checkouts)/\(name)/Package.swift")
            }
            for name in Self.above([fork] + swaps.map(\.fork), in: manifests) {
                for side in [fork, original] { try await Self.raise(name, in: side + below, counter) }
            }
        }

        static func above(_ packages: [Swift.String], in manifests: [Swift.String: Swift.String]) -> [Swift.String] {
            typealias Package = Benchmark.Suite.Package
            let named = manifests.mapValues { Harness.packages(in: $0).map(Package.identity(of:)) }
            var reached = Swift.Set(packages.map(Package.identity(of:)))
            var found: [Swift.String] = []
            while true {
                let more = named.filter { !reached.contains(Package.identity(of: $0.key)) && !reached.isDisjoint(with: $0.value) }.map(\.key)
                guard !more.isEmpty else { return found.sorted() }
                found += more
                reached.formUnion(more.map(Package.identity(of:)))
            }
        }

        private static func raise(_ name: Swift.String, in package: Swift.String, _ counter: Counter) async throws(Fleet::Fleet.Error) {
            guard Fleet.CI.Command.text(atPath: "\(package)/.build/checkouts/\(name)/Package.swift") != nil else { return }
            let copy = "\(package)/.build/raised/\(name)"
            _ = try await counter.run(["swift", "package", "edit", name, "--path", copy], in: package)
            guard let manifest = Fleet.CI.Command.text(atPath: "\(copy)/Package.swift") else { throw .process("swift package edit left no copy of \(name)") }
            try Fleet.Application.Compose.write(Harness.raised(manifest), at: "\(copy)/Package.swift")
        }

        static func swap(
            _ package: Swift.String,
            _ swaps: [Fleet::Fleet.Fork.Eval.Swap],
            mirroring graph: [Fleet::Fleet.Fork.Eval.Swap]
        ) throws(Fleet::Fleet.Error) {
            let path = "\(package)/Package.swift"
            let mirrored = Swift.Set(swaps + graph).sorted { ($0.original, $0.fork) < ($1.original, $1.fork) }
            guard !mirrored.isEmpty, let manifest = Fleet.CI.Command.text(atPath: path) else { return }
            let configuration = "\(package)/.swiftpm/configuration"
            try Fleet.Application.Compose.make(configuration)
            try Fleet.Application.Compose.write(Fleet::Fleet.Fork.Eval.Swap.mirrors(mirrored).serialize() + "\n", at: "\(configuration)/mirrors.json")
            try Fleet.Application.Compose.write(Fleet::Fleet.Fork.Eval.Swap.swapped(manifest, swaps), at: path)
        }
    }

    extension Fleet.Application.Fork.Eval.Sides {
        private func timed(_ below: Swift.String, _ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            func counted() async throws(Fleet::Fleet.Error) -> [Found.Pair] {
                let before = try await Self.thresholds(of: original + below, into: "\(work)/thresholds-original", counter)
                let after = try await Self.thresholds(of: fork + below, into: "\(work)/thresholds-fork", counter)
                return before.sorted { $0.key < $1.key }.map { suite, amounts in
                    (suite, .success(amounts), after[suite].map(Found.Outcome.success) ?? .failure(.process("the benchmark gave no measure")))
                }
            }
            var found = Found(try await counted())
            await found.recount(reached: reached) { named in
                do throws(Fleet::Fleet.Error) {
                    return try await counted()
                } catch {
                    return named.map { ($0, .failure(error), .failure(error)) }
                }
            }
            return found
        }

        private static func thresholds(
            of package: Swift.String,
            into folder: Swift.String,
            _ counter: Counter
        ) async throws(Fleet::Fleet.Error) -> [Swift.String: Fleet::Fleet.Fork.Eval.Amounts] {
            Fleet.Application.Sweep.remove(folder)
            try Fleet.Application.Compose.make(folder)
            let metrics = ["mallocCountTotal", "instructions", "cpuTotal", "wallClock"].flatMap { ["--metric", $0] }
            _ = try await counter.run(
                Counter.steady + ["swift", "package", "--disable-sandbox", "--allow-writing-to-directory", folder, "benchmark"]
                    + ["--format", "metricP90AbsoluteThresholds", "--path", folder, "--no-progress"] + metrics,
                in: package
            )
            var found: [Swift.String: Fleet::Fleet.Fork.Eval.Amounts] = [:]
            for entry in Fleet.Application.Fork.Surface.entries(of: folder) where entry.hasSuffix(".p90.json") {
                guard let text = Fleet.CI.Command.text(atPath: "\(folder)/\(entry)"), let amounts = Fleet::Fleet.Fork.Eval.Amounts(thresholds: text) else { continue }
                found[Swift.String(entry.dropLast(".p90.json".count))] = amounts
            }
            guard !found.isEmpty else { throw .process("package-benchmark wrote no measure") }
            return found
        }
    }

    extension Fleet.Application.Fork.Eval.Sides {
        static let passes = 200

        private func tasks(_ below: Swift.String, _ targets: [Swift.String], _ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            let sources = try Fleet.Application.Fork.Own.sources(of: original).map(\.text)
            var found = Found()
            for target in targets {
                do throws(Fleet::Fleet.Error) {
                    let before = "\(try await Self.built(target, in: original + below, counter))/\(target)"
                    let after = "\(try await Self.built(target, in: fork + below, counter))/\(target)"
                    let listed = try await counter.run([before, "run", "--dry-run", "none"])
                    found.add(await Self.counted(Harness.tasks(listed, of: sources), before: before, after: after, counter, reached: reached))
                } catch {
                    found.unmeasured.append(.init(suite: target, reason: "\(error)"))
                }
            }
            return found
        }

        private static func counted(
            _ tasks: [Swift.String],
            before: Swift.String,
            after: Swift.String,
            _ counter: Counter,
            reached: Reached
        ) async -> Found {
            let outcomes = await Async.Fanout().map(tasks) { task in
                (task, await Self.passed(task, "original", before, counter), await Self.passed(task, "fork", after, counter))
            }
            var found = Found(outcomes)
            if counter.valgrind { await Self.instruct(&found, before: before, after: after, counter, reached: reached) }
            await found.recount(reached: reached) { named in
                await Async.Fanout().map(named) { task in
                    (
                        task, await Self.sample(task, "original", before, counter),
                        await Self.sample(task, "fork", after, counter)
                    )
                }
            }
            return found
        }

        private static func sample(
            _ task: Swift.String,
            _ side: Swift.String,
            _ program: Swift.String,
            _ counter: Counter
        ) async -> Found.Outcome {
            var outcome = await Self.passed(task, side, program, counter)
            guard counter.valgrind, case .success(var amounts) = outcome else { return outcome }
            amounts.values[.instructions] = await Self.instructions(task, program, counter)
            outcome = .success(amounts)
            return outcome
        }

        private static func instruct(
            _ found: inout Found,
            before: Swift.String,
            after: Swift.String,
            _ counter: Counter,
            reached: Reached
        ) async {
            let instructions = await Async.Fanout().map(Fleet::Fleet.Fork.Eval.Measure.slower(found.measures, known: reached)) { task in
                (task, await Self.instructions(task, before, counter), await Self.instructions(task, after, counter))
            }
            for (task, first, last) in instructions {
                guard let first, let last else { continue }
                found.measures.append(.init(suite: task, metric: .instructions, before: first, after: last))
            }
        }

        private static func instructions(_ task: Swift.String, _ program: Swift.String, _ counter: Counter) async -> Swift.Int? {
            guard let once = await counter.instructions(Self.pass(task, program, 1, into: "\(counter.records)/none")),
                let more = await counter.instructions(Self.pass(task, program, 1 &+ Self.passes, into: "\(counter.records)/none"))
            else { return nil }
            return Fleet::Fleet.Fork.Eval.Amounts([.instructions: more]).less(.init([.instructions: once]), over: Self.passes).values[.instructions]
        }

        private static func passed(
            _ task: Swift.String,
            _ side: Swift.String,
            _ program: Swift.String,
            _ counter: Counter
        ) async -> Found.Outcome {
            do throws(Fleet::Fleet.Error) {
                return .success(try await Self.amounts(task, side, program, counter))
            } catch {
                return .failure(error)
            }
        }

        private static func amounts(
            _ task: Swift.String,
            _ side: Swift.String,
            _ program: Swift.String,
            _ counter: Counter
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Fork.Eval.Amounts {
            let record = "\(counter.records)/\(Package::Package.Module(of: "\(side) \(task)").name)"
            Fleet.Application.Sweep.remove(record)
            let once = try await counter.count(Self.pass(task, program, 1, into: record), as: "\(side) once \(task)", instructions: false)
            let more = try await counter.count(Self.pass(task, program, 1 &+ Self.passes, into: record), as: "\(side) more \(task)", instructions: false)
            var amounts = more.less(once, over: Self.passes)
            amounts.values[.cpu] = nil
            amounts.values[.wall] = Fleet.CI.Command.text(atPath: record).flatMap(Fleet::Fleet.Fork.Eval.Amounts.nanoseconds)
            return amounts
        }

        private static func pass(_ task: Swift.String, _ program: Swift.String, _ passes: Swift.Int, into record: Swift.String) -> [Swift.String] {
            [program, "run", "--tasks", task, "--sizes", "1024", "--cycles", "1", "--iterations", "\(passes)", "--min-duration", "0s"]
                + ["--mode", "replace-all", record]
        }

        private static func built(_ target: Swift.String, in package: Swift.String, _ counter: Counter) async throws(Fleet::Fleet.Error) -> Swift.String {
            _ = try await counter.run(["swift", "build", "-c", "release", "--product", target], in: package)
            return try await Self.products(of: package, counter)
        }
    }

    extension Fleet.Application.Fork.Eval.Sides {
        private func executables(
            _ below: Swift.String,
            _ targets: [Swift.String],
            _ counter: Counter,
            reached: Reached
        ) async throws(Fleet::Fleet.Error) -> Found {
            func counted(_ chosen: [Swift.String]) async -> [Found.Pair] {
                var pairs: [Found.Pair] = []
                for target in chosen {
                    let before = await Self.executable(target, "original", in: original + below, counter)
                    pairs.append((target, before, await Self.executable(target, "fork", in: fork + below, counter)))
                }
                return pairs
            }
            var found = Found(await counted(targets))
            await found.recount(reached: reached, counted)
            return found
        }

        private static func executable(_ target: Swift.String, _ side: Swift.String, in package: Swift.String, _ counter: Counter) async -> Found.Outcome {
            do throws(Fleet::Fleet.Error) {
                let folder = try await Self.built(target, in: package, counter)
                return .success(try await counter.count(["\(folder)/\(target)"], as: "\(side) \(target)"))
            } catch {
                return .failure(error)
            }
        }
    }
#endif
