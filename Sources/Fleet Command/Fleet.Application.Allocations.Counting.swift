#if Command
    internal import Cardinal
    internal import Source
    internal import Source_Identity
    internal import Source_Swift
    package import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    internal import Package

    extension Fleet.Application.Allocations {
        struct Counting {
            let library: Fleet::Fleet.Counted.Manifest.Library
            var plan: Source::Source.Swift.Plan
            let declared: Swift.Int
            var written: [Swift.String]
            var byHand: [Swift.String] = []
            var imports: [Swift.String] = []
            var guarded: [Swift.String] = []
            var passed: [Swift.String] = []
            var modules: Swift.Set<Swift.String> = []
            var foreign: [(product: Swift.String, location: Swift.String)] = []
            var broken: Swift.String?
            var unread: [Swift.String] = []
            var halted: [Halted] = []
            var refused: [(declaration: Swift.String, message: Swift.String)] = []
            var stopped: [Swift.String] = []
            var unlinked = false
            var timedOut: [Swift.String] = []
            var threw: [Swift.String] = []
            var limit = Benchmark.Suite.limit
            var counts: [Swift.String: Swift.Int] = [:]
            var expected: [Swift.String: Swift.Int] = [:]
            var grown: [Swift.String: Benchmark.Suite.Growth] = [:]
            var unmeasured: [(declaration: Swift.String, reason: Swift.String)] = []
            var declarations: [Source::Source.Swift.Declaration] = []
            var decided: [Swift.String: Swift.Bool] = [:]
            var entries: [Swift.String: Swift.String] = [:]
            var types = Source::Source.Swift.Types()
            var recorded: Swift.Set<Swift.String> = []
            var shadowed: [Swift.String] = []
            var unnamed = false
            var spent: Swift.Set<Swift.String> = []
            var tests: [Swift.String: Swift.String] = [:]
            var beside: [Swift.String] = []
            var skipped: Swift.Set<Swift.String> = []
            var laid: Benchmark.Suite?
            var isRevised = true
        }
    }

    extension Fleet.Application.Allocations.Counting {
        typealias Growth = (
            call: Swift.String,
            small: Benchmark.Suite.Growth.Amounts,
            large: Benchmark.Suite.Growth.Amounts,
            product: (small: Benchmark.Suite.Growth.Amounts, large: Benchmark.Suite.Growth.Amounts)?
        )

        init(
            library: Fleet::Fleet.Counted.Manifest.Library,
            declarations: [Source::Source.Swift.Declaration],
            types: Source::Source.Swift.Types,
            written: [Swift.String],
            recorded: Swift.Set<Swift.String>,
            spent: Swift.Set<Swift.String> = []
        ) {
            let declarations = Source::Source.Swift.distinguishing(results: declarations)
            var plan = Source::Source.Swift.plan(declarations, types: types, vocabulary: .fleet, spent: spent)
            let entries = Source::Source.Swift.entries(recorded: recorded, in: declarations)
            let named = Swift.Set(entries.values)
            let byHand = plan.calls.filter { named.contains($0.declaration) }
            let grown = plan.growth.filter { named.contains($0.declaration) }
            plan = plan.removing(values: [], calls: Swift.Set(byHand.map(\.test) + grown.map(\.test)))
            plan.unsized += Swift.Set(grown.map(\.declaration)).sorted().map { .init(declaration: $0, reason: Source::Source.Swift.Plan.Refusal.byHand) }
            self.init(
                library: library,
                plan: plan,
                declared: declarations.count { $0.kind != .enumCase && !$0.stored },
                written: written
            )
            self.declarations = declarations
            self.entries = entries
            self.byHand = Swift.Array(Swift.Set(byHand.map(\.declaration))).sorted()
            self.types = types
            self.recorded = recorded
            self.spent = spent
        }

        mutating func share(_ shared: Source::Source.Swift.Types.Shared, spent: Swift.Set<Swift.String> = []) {
            types.shared = shared
            self.spent.formUnion(spent)
            replan(knowing: .init())
        }

        mutating func replan(knowing more: Source::Source.Swift.Types) {
            var types = self.types
            types.merge(more)
            var again = planned(knowing: types, spent: spent)
            again.imports = imports
            again.guarded = guarded
            again.passed = passed
            again.modules = modules
            again.foreign = foreign
            again.limit = limit
            again.unread = unread
            again.tests = tests
            again.beside = beside
            self = again
        }

        private func planned(knowing types: Source::Source.Swift.Types, spent: Swift.Set<Swift.String>) -> Self {
            .init(library: library, declarations: declarations, types: types, written: written, recorded: recorded, spent: spent)
        }

        private mutating func replan(without maker: Swift.String) {
            let kept = Swift.Set(plan.calls.map(\.test) + plan.growth.map(\.test))
            let before = planned(knowing: types, spent: spent).plan
            let dropped = Swift.Set(before.calls.map(\.test) + before.growth.map(\.test)).subtracting(kept)
            spent.insert(maker)
            isRevised = true
            plan = planned(knowing: types, spent: spent).plan.removing(values: [], calls: dropped)
        }

        mutating func lay() {
            laid = suite
            skipped = []
            isRevised = false
        }

        mutating func leave(out tests: Swift.Set<Swift.String>) {
            skipped.formUnion(tests)
            plan = plan.removing(values: [], calls: tests)
        }

        var run: Benchmark.Suite { laid ?? suite }

        mutating func lower(_ outcome: Benchmark.Suite.Outcome) {
            for (name, count) in outcome.counted {
                let call = entries[name] ?? name
                if let before = counts[call] { counts[call] = Swift.min(before, count) }
            }
            for (name, value) in outcome.expected {
                let call = entries[name] ?? name
                if let before = expected[call] { expected[call] = Swift.min(before, value) }
            }
            for (name, again) in outcome.grown {
                grown[name]?.lower(to: again)
            }
        }

        mutating func take(counted: [Swift.String: Swift.Int], expected: [Swift.String: Swift.Int]) {
            counts = [:]
            self.expected = [:]
            for (name, count) in counted { counts[entries[name] ?? name] = count }
            for (name, value) in expected { self.expected[entries[name] ?? name] = value }
        }
    }

    extension Fleet.Application.Allocations.Counting {
        var module: Swift.String { Package::Package.Module(of: library.target).name }

        var file: Swift.String {
            let test = Benchmark.Suite.Package.test(library.target)
            return "Tests/\(test)/\(test).swift"
        }

        var suite: Benchmark.Suite {
            .init(
                module: module,
                imports: imports,
                guarded: guarded + plan.imports,
                plan: plan,
                shadowed: shadowed,
                selected: types.selected(among: declarations),
                limit: limit,
                importing: library.isTest ? .omitted : .written
            )
        }

        var names: Swift.String {
            Benchmark.Suite.names(shadowed, module: module, imports: imports, guarded: guarded + plan.imports)
        }

        private var codes: [Swift.String: [Swift.String]] {
            let names = Source::Source.Swift.Declaration.Names(declarations)
            let counted = declarations.filter { $0.kind != .enumCase && !$0.stored }
            return Swift.Dictionary(grouping: counted, by: names.name(of:)).mapValues { $0.map(\.code).sorted() }
        }

        var places: [Swift.String: Source::Source.Identity] {
            codes.reduce(into: [:]) { places, entry in places[entry.key] = .init([library.target, entry.key], code: entry.value) }
        }

        var spoken: [Swift.String: Swift.String] { codes.mapValues { $0.joined(separator: "\n") } }

        var conditions: [Swift.String] { Swift.Set(declarations.compactMap(\.condition)).sorted() }

        var absent: Swift.Set<Swift.String> {
            Benchmark.Suite.Platform.absent(entries: declarations.filter { $0.kind != .enumCase && !$0.stored }, decided: decided)
        }

        var live: Swift.Bool { !unlinked && (!plan.calls.isEmpty || !written.isEmpty || !conditions.isEmpty) }

        var waiting: Self {
            var waiting = self
            waiting.plan = plan.removing(values: Swift.Set(plan.values.map(\.name)), calls: Swift.Set(plan.calls.map(\.test) + plan.growth.map(\.test)))
            waiting.written = []
            waiting.declarations = []
            return waiting
        }

        var results: [Result] {
            var results: [Result] = []
            let generated = Swift.Set(plan.calls.map(\.test))
            let byHand = Swift.Set(counts.keys).subtracting(generated)
            for call in plan.calls.sorted(by: { $0.declaration < $1.declaration }) where !byHand.contains(call.declaration) {
                guard let count = counts[call.test] else { continue }
                let named = Fleet::Fleet.Counted.Baseline.Call(target: library.target, call: call.identity, labels: call.labels)
                results.append(.init(call: call.declaration, count: count, expected: expected[call.test] ?? call.expected, byHand: false, key: call.test, named: named, values: call.values))
            }
            for (name, count) in counts.sorted(by: { $0.key < $1.key }) where !generated.contains(name) {
                results.append(.init(call: name, count: count, expected: expected[name] ?? 0, byHand: true, key: name, named: written(name), values: Self.byHand))
            }
            return results
        }

        static let byHand = "written by hand"

        func named(_ entry: Swift.String) -> [Fleet::Fleet.Counted.Baseline.Call] {
            let names = Source::Source.Swift.Declaration.Names(declarations)
            let named = declarations.filter { $0.kind != .enumCase && !$0.stored && !$0.isExcluded && names.name(of: $0) == entry }
            return Swift.Set(named.map { .init(target: library.target, call: $0.identity, labels: $0.labels) }).sorted { $0.call < $1.call }
        }

        func written(_ entry: Swift.String) -> Fleet::Fleet.Counted.Baseline.Call {
            let named = named(entry)
            return named.count == 1 ? named[0] : .init(target: library.target, call: entry)
        }

        var alone: Swift.Set<Swift.String> {
            let live = declarations.filter { $0.kind != .enumCase && !$0.stored && !$0.isExcluded }
            func single(_ name: (Source::Source.Swift.Declaration) -> Swift.String) -> [Swift.String] {
                Swift.Dictionary(grouping: live, by: name).filter { Swift.Set($0.value.map(\.identity)).count == 1 }.map(\.key)
            }
            return Swift.Set(single(\.labels) + single { Source::Source.Swift.Declaration.signature(of: $0.identity) })
        }

        var growth: [Growth] {
            let alone = Swift.Dictionary(grouping: plan.growth.filter { $0.input != nil }, by: \.declaration)
            return plan.growth.filter { $0.input == nil }.compactMap { call in
                guard let together = grown[call.test],
                    let judged = Benchmark.Suite.Growth.judged(
                        together: together,
                        alone: (alone[call.declaration] ?? []).compactMap { grown[$0.test] },
                        of: Cardinal(Swift.UInt(Swift.max(0, call.inputs)))
                    )
                else { return nil }
                return (call.declaration, judged.small, judged.large, judged.product)
            }.sorted { $0.call < $1.call }
        }

        var uncounted: [(declaration: Swift.String, reason: Swift.String, message: Swift.String?)] {
            let absent = absent
            return everyUncounted.filter { !absent.contains($0.declaration) }
        }

        var unsized: [(declaration: Swift.String, reason: Swift.String)] {
            let absent = absent
            let measured = Swift.Set(growth.map(\.call))
            var listed: Swift.Set<Swift.String> = []
            return (unmeasured + plan.unsized.map { ($0.declaration, $0.reason) }).filter {
                !absent.contains($0.declaration) && !measured.contains($0.declaration) && listed.insert($0.declaration).inserted
            }
        }

        var failures: [Swift.String] {
            let unread = unread.map(Benchmark.Suite.Records.advice(for:))
            if let broken { return ["the hand-written file of \(library.target) does not compile: \(broken)"] + unread }
            return halted.map(\.text) + unread + unprinted.map { "the hand-written counted call for \($0) printed no count" }
                + uncounted.filter { $0.reason == Source::Source.Swift.Plan.Refusal.silent }.map {
                    "the hand-written counted call for \($0.declaration) printed no count"
                }
        }

        private var unprinted: [Swift.String] {
            library.isTest ? recorded.subtracting(counts.keys).sorted() : []
        }

        private var everyUncounted: [(declaration: Swift.String, reason: Swift.String, message: Swift.String?)] {
            let named = Swift.Set(counts.keys)
            let lost = Swift.Set(byHand).union(entries.values).subtracting(named)
            let done = named.union(lost)
            var uncounted: [(declaration: Swift.String, reason: Swift.String, message: Swift.String?)] =
                plan.refusals.filter { !done.contains($0.declaration) }.map { ($0.declaration, $0.reason, $0.detail) }
            uncounted += refused.filter { !done.contains($0.declaration) }.map {
                ($0.declaration, Source::Source.Swift.Plan.Refusal.reason(refused: $0.message), $0.message)
            }
            let silent = broken == nil ? Source::Source.Swift.Plan.Refusal.silent : Source::Source.Swift.Plan.Refusal.unbuilt
            let why = unlinked ? Source::Source.Swift.Plan.Refusal.unlinked : silent
            uncounted += lost.sorted().map { ($0, why, broken) }
            uncounted += timedOut.filter { !done.contains($0) }.map { ($0, Source::Source.Swift.Plan.Refusal.timedOut, nil) }
            uncounted += threw.filter { !done.contains($0) }.map { ($0, Source::Source.Swift.Plan.Refusal.threw, nil) }
            uncounted += stopped.filter { !done.contains($0) }.map { ($0, Source::Source.Swift.Plan.Refusal.stopped, nil) }
            uncounted += plan.calls.filter { counts[$0.test] == nil && !done.contains($0.declaration) }.map {
                ($0.declaration, unlinked ? Source::Source.Swift.Plan.Refusal.unlinked : Source::Source.Swift.Plan.Refusal.unprinted, nil)
            }
            return uncounted
        }
    }

    extension Fleet.Application.Allocations.Counting {
        mutating func take(unlinked output: Swift.String) -> Swift.Bool {
            guard library.dynamic, live, Benchmark.Suite.Outcome.unlinked(output) else { return false }
            unlinked = true
            unmeasured += plan.growth.map { ($0.declaration, Source::Source.Swift.Plan.Refusal.unlinked) }
            return true
        }

        mutating func take(ambiguous names: Swift.Set<Swift.String>) -> Swift.Bool {
            let new = names.subtracting(shadowed)
            guard !unnamed, !new.isEmpty else { return false }
            shadowed = (shadowed + new).sorted()
            return true
        }

        mutating func take(ambiguousMembers messages: [Swift.String: Swift.String]) -> Swift.Bool {
            let selected = plan.selecting(members: messages, of: module)
            guard selected != plan else { return false }
            plan = selected
            return true
        }

        mutating func take(unnamed output: Swift.String) -> Swift.Bool {
            guard !shadowed.isEmpty, Benchmark.Suite.Outcome.unnamed(output, test: Benchmark.Suite.Package.test(library.target)) else { return false }
            shadowed = []
            unnamed = true
            return true
        }

        mutating func take(trapped value: Swift.String) -> Swift.Bool {
            guard let trapped = plan.values.first(where: { $0.name == value }) else { return false }
            if let maker = trapped.maker {
                replan(without: maker)
                return true
            }
            let before = plan
            isRevised = true
            plan = plan.removing(values: [value], calls: [])
            let calls = Swift.Set(plan.calls.map(\.test))
            let growth = Swift.Set(plan.growth.map(\.test))
            threw += before.calls.filter { !calls.contains($0.test) }.map(\.declaration)
            unmeasured += before.growth.filter { !growth.contains($0.test) }.map { ($0.declaration, Source::Source.Swift.Plan.Refusal.threw) }
            return true
        }

        mutating func take(again test: Swift.String) -> Swift.Bool {
            let fresh = plan.bare(under: test).filter { !spent.contains($0) }
            guard !fresh.isEmpty else { return false }
            for entry in fresh { replan(without: entry) }
            return true
        }

        mutating func take(stopped test: Swift.String) -> Swift.Bool {
            if keep(measured: test) { return true }
            let growth = plan.growth.filter { $0.test == test }
            guard !growth.isEmpty else { return false }
            unmeasured += growth.map { ($0.declaration, Source::Source.Swift.Plan.Refusal.stopped) }
            leave(out: [test])
            return true
        }

        mutating func take(halted test: Swift.String, why: Swift.String, among texts: [Swift.String]) -> Swift.Bool {
            guard let name = texts.lazy.compactMap({ Benchmark.Suite.Records.function(testing: test, in: $0) }).first,
                !halted.contains(where: { $0.name == name })
            else { return false }
            halted.append(.init(test: test, name: name, why: why))
            return true
        }

        private mutating func keep(measured test: Swift.String) -> Swift.Bool {
            guard let index = plan.growth.firstIndex(where: { $0.test == test }),
                plan.growth[index].keep(first: Cardinal(Swift.UInt((grown[test]?.amounts ?? []).count)))
            else { return false }
            isRevised = true
            return true
        }

        mutating func take(timedOut all: Swift.Set<Swift.String>) -> [Swift.String] {
            let tests = all.filter { !keep(measured: $0) }
            guard !tests.isEmpty else { return [] }
            let calls = plan.calls.filter { tests.contains($0.test) }
            let growth = plan.growth.filter { tests.contains($0.test) }
            timedOut += calls.map(\.declaration)
            unmeasured += growth.map { ($0.declaration, Source::Source.Swift.Plan.Refusal.timedOut) }
            leave(out: tests)
            let known = Swift.Set(calls.map(\.test) + growth.map(\.test))
            return tests.subtracting(known).sorted()
        }
    }
#endif
