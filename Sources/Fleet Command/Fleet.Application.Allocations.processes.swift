#if Command
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite

    extension Fleet.Application.Allocations {
        static let processes = 5

        func apart(
            _ countings: inout [Counting],
            scratch: Swift.String,
            baseline: inout Fleet::Fleet.Counted.Baseline,
            original: inout Original,
            kept: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            var over: [(index: Swift.Int, result: Counting.Result, same: Fleet::Fleet.Counted.Baseline.Call)] = []
            for index in countings.indices {
                let alone = countings[index].alone
                for result in countings[index].results {
                    guard case .counted(let before) = baseline.original(of: result.named, alone: alone, on: result.values), result.count > before,
                        let same = baseline.same(as: result.named, alone: alone)
                    else { continue }
                    over.append((index, result, same))
                }
            }
            guard !over.isEmpty else { return }
            let missing = over.map(\.same).filter { baseline.counts[$0]?.apart == nil }
            if !missing.isEmpty {
                if !original.isBuilt { _ = try await counted(&original) }
                guard original.isBuilt else { return }
                for call in missing {
                    guard let counting = original.countings.first(where: { $0.library.target == call.target }),
                        let result = counting.results.first(where: { $0.named == call })
                    else { continue }
                    baseline.counts[call]?.apart = try await apart(result, of: counting, scratch: "\(build)/\(Self.comparisons)")
                }
                try Fleet.Application.Compose.write(baseline.kept + "\n", at: kept)
            }
            for (index, result, same) in over where countings.indices.contains(index) {
                guard let before = baseline.counts[same]?.apart, let count = try await apart(result, of: countings[index], scratch: scratch) else { continue }
                baseline.counts[same]?.count = before
                countings[index].counts[result.key] = count
            }
        }

        static func function(of result: Counting.Result, in counting: Counting) throws(Fleet::Fleet.Error) -> Swift.String? {
            let test = counting.tests[result.key] ?? result.key
            guard result.byHand else { return test }
            for file in counting.written {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                if let name = Benchmark.Suite.Records.function(testing: test, in: text) { return name }
            }
            return nil
        }

        static func falling(_ countings: [Counting]) throws(Fleet::Fleet.Error) -> [Swift.String]? {
            var names: Swift.Set<Swift.String> = []
            for counting in countings where counting.live {
                for result in counting.results where result.count > 0 {
                    guard let name = try Self.function(of: result, in: counting) else { return nil }
                    names.insert(name)
                }
                for (name, grown) in counting.grown where grown.amounts.contains(where: { $0.calls > 0 || $0.bytes > 0 }) {
                    names.insert(name)
                }
            }
            return Halted.patterns(of: names.sorted())
        }

        private func apart(_ result: Counting.Result, of counting: Counting, scratch: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Int? {
            let test = counting.tests[result.key] ?? result.key
            guard let name = try Self.function(of: result, in: counting) else { return nil }
            let filter = Halted(test: test, name: name, why: "").pattern
            let file = try Fleet.Application.Compose.path(Self.basename(counting.file))
            func counted(_ run: Run) -> [Swift.Int] {
                let outcome = Benchmark.Suite.Outcome.run(run.text, file: file, suite: counting.suite)
                return outcome.counted.filter { (counting.entries[$0.key] ?? $0.key) == result.key }.map(\.value)
            }
            var runner = try Self.runner(of: counting, in: scratch)
            var counts: [Swift.Int] = []
            for _ in 0..<Self.processes {
                if let program = runner {
                    let found = counted(try await self.run(scratch, by: [program, "--testing-library", "swift-testing"], only: [filter]))
                    counts += found
                    guard found.isEmpty else { continue }
                    runner = nil
                }
                counts += counted(try await self.run(scratch, only: [filter]))
            }
            return counts.sorted().dropFirst(counts.count / 2).first
        }
    }
#endif
