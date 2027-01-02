#if Command
    import Console
    import File_System
    import JSON
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite

    extension Fleet.Application.Secrets {
        static let building =
            "swift build --build-tests -c release -Xswiftc -enable-testing -Xcc -DSWIFT_CPU_SECRET_VALGRIND --scratch-path .build/valgrind"

        static func isTest(_ object: Swift.String) -> Swift.Bool {
            object.split(separator: "/").contains { $0.hasSuffix(".build") && $0.contains(" Tests") }
        }

        func ran(_ package: Swift.String, from origin: Origin, read: [Entry]?) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let log = try await log(of: origin.folder)
            let run = read.map(log.judged) ?? log
            guard !run.marks.isEmpty else {
                throw .configuration("no mark ran: build the tests with \(Self.building), pass --build .build/valgrind, and run a test that calls a marked function")
            }
            let placed = run.marks.union(run.releases).compactMap(Run.Report.symbol(of:))
            let names = try await Fleet.Application.Coverage.demangle(Swift.Set(run.steps.map(\.function) + placed).filter { $0.hasPrefix("$s") })
            for line in Self.lines(package, run, from: origin, unrun: read.map(run.unrun), names: names, json: json) { print(line) }
            return run.isClean
        }

        private func log(of build: Swift.String) async throws(Fleet::Fleet.Error) -> Run {
            let products = "\(self.build)/out/Products/\(build)"
            let runners = try Fleet.Application.Allocations.files(under: products) { $0.hasSuffix("-test-runner") }
            guard !runners.isEmpty else {
                throw .configuration("0 test runners under \(products): build the tests with \(Self.building) and pass --build .build/valgrind")
            }
            let folder = "\(self.build)/secrets"
            try Fleet.Application.Compose.make(folder)
            try Fleet.Application.Compose.write("#define _GNU_SOURCE\n\(Benchmark.Callgrind.sigsuspend)", at: "\(folder)/sigsuspend.c")
            let compiled = try await Fleet.Application.Sweep.Lint.run(["clang", "-O1", "-shared", "-fPIC", "\(folder)/sigsuspend.c", "-o", "\(folder)/sigsuspend.so"])
            guard compiled.code == 0 else { throw .process("the preloaded library does not compile: \(compiled.err)") }
            let library = try Fleet.Application.Rename.resolved("\(folder)/sigsuspend.so")
            var run = Run()
            var tested = false
            for (index, runner) in runners.sorted().enumerated() {
                let log = "\(folder)/run-\(index).xml"
                Fleet.Application.Sweep.remove(log)
                let ended = try await Fleet.Application.Sweep.Lint.run(
                    Run.environment(preloading: "\(library)") + Run.command(log: log) + [runner, "--testing-library", "swift-testing"]
                        + (filter.isEmpty ? [] : ["--filter", filter])
                )
                if ended.code == 69 { continue }
                guard ended.code == 0 else {
                    throw .process("\(Run.failure(ended.err)) (\(ended.code)), in \(runner): \(Fleet.Application.Fork.Eval.Counter.tail(ended.out + "\n" + ended.err))")
                }
                guard let text = Fleet.CI.Command.text(atPath: log) else { throw .filesystem("valgrind left no \(log)") }
                run.add(try Run(text))
                tested = true
            }
            guard tested else { throw .configuration("no test of any test runner under \(products) ran" + (filter.isEmpty ? "" : " that matches --filter \(filter)")) }
            return run
        }
    }

    extension Fleet.Application.Secrets {
        static func lines(
            _ package: Swift.String,
            _ run: Run,
            from origin: Origin,
            unrun: [Entry]?,
            names: [Swift.String: Swift.String],
            json: Swift.Bool
        ) -> [Swift.String] {
            let steps = run.steps.sorted { ($0.kind.rawValue, $0.line, $0.function, $0.mark ?? "", $0.earlier ?? "") < ($1.kind.rawValue, $1.line, $1.function, $1.mark ?? "", $1.earlier ?? "") }
            func count(_ kind: Entry.Kind) -> Swift.Int { Swift.Set(steps.filter { $0.kind == kind }.map(\.line)).count }
            let leaks = Swift.Set(steps.filter { $0.kind == .branch || $0.kind == .address }.map { [$0.kind.rawValue, $0.line] }).count
            let isCoarse = run.errors > Run.detailed
            func named(_ line: Swift.String) -> Swift.String { Run.Report.named(line, names) }
            if json {
                let head = JSON.object([
                    ("package", .string(package)), ("build", .string(origin.folder)), ("compiler", .string(origin.name)), ("marks", .number(run.marks.count)),
                    ("leaks", .number(leaks)),
                    ("unknown", .number(count(.unknown))), ("traps", .number(count(.trap))), ("releases", .number(run.releases.count)), ("runtime", .number(run.runtime.count)),
                    ("destroys", .number(run.destroys.count)),
                    ("proven", .bool(run.isProven)), ("coarse", .bool(isCoarse)), ("compared", .bool(unrun != nil)), ("clean", .bool(run.isClean)),
                ])
                return [head.serialize()]
                    + steps.map { step in
                        JSON.object([
                            ("kind", .string(step.kind.rawValue)), ("in", .string(names[step.function] ?? step.function)), ("line", .string(named(step.line))),
                            ("what", .string(step.what)), ("mark", .string(named(step.mark ?? ""))), ("earlier", .string(step.earlier ?? "")), ("read", .bool(step.isRead)),
                        ]).serialize()
                    }
                    + run.unseen.map { JSON.object([("kind", .string("unseen")), ("line", .string(named($0)))]).serialize() }
                    + (unrun ?? []).map { JSON.object([("kind", .string($0.kind.rawValue)), ("in", .string($0.function)), ("line", .string($0.line)), ("only", .string("reading"))]).serialize() }
            }
            var lines = [
                "\(package) (\(origin.folder), \(origin.name)): \(run.marks.count) marks ran; \(leaks) lines depended on a secret "
                    + "(branch \(count(.branch)), address \(count(.address))); \(count(.unknown)) unknown; \(count(.trap)) traps; "
                    + "\(run.releases.count) releases; \(run.elsewhere) reports in the tests' own code"
            ]
            lines += steps.map { step in
                "    \(step.kind.rawValue) \(named(step.line)) in \(names[step.function] ?? step.function)" + (step.what.isEmpty ? "" : ": \(step.what)")
                    + (step.mark.map { "; marked at \(named($0))" } ?? "") + (step.earlier.map { " by an earlier call, \($0)" } ?? "")
                    + (unrun == nil ? "" : step.isRead ? "; the reading names it too" : "; the reading does not name it")
            }
            lines += run.releases.sorted().map { "    release \(named($0))" }
            lines += run.runtime.sorted().map { "    noise \(named($0)): the Swift runtime read its own type metadata before it was set; no mark reaches it and it does not fail the run" }
            lines += run.destroys.sorted().map {
                "    noise \(named($0)): a destroy the compiler wrote read an enum's case number beside spare bits that are never set; no mark reaches it and it does not fail the run"
            }
            lines += run.unseen.map { "    mark \(named($0)): nothing was seen of its secret; another mark hides it, or it stands on a copy" }
            lines += (unrun ?? []).map { "    only the reading: \($0.kind.rawValue) \($0.line) in \($0.function)" }
            if !run.isProven { lines.append("not proven: no marked secret was seen to arrive anywhere, so the marks may stand on copies") }
            if isCoarse {
                lines.append("valgrind made \(run.errors) reports; after \(Run.detailed) it tells two apart by their two innermost calls only, so run the tests in parts with --filter")
            }
            return lines
        }
    }
#endif
