#if Command
    import Fleet
    import Fleet_Counted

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
                    let isAlone = alone.contains(result.named.labels)
                    guard case .counted(let before) = baseline.original(of: result.named, alone: isAlone, on: result.values), result.count > before,
                        let same = baseline.same(as: result.named, alone: isAlone)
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
            for (index, result, same) in over {
                guard let before = baseline.counts[same]?.apart, let count = try await apart(result, of: countings[index], scratch: scratch) else { continue }
                baseline.counts[same]?.count = before
                countings[index].counts[result.key] = count
            }
        }

        private func apart(_ result: Counting.Result, of counting: Counting, scratch: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Int? {
            let test = counting.tests[result.key] ?? result.key
            var name: Swift.String? = result.byHand ? nil : test
            for file in counting.written where name == nil {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                name = Fleet::Fleet.Counted.Records.function(testing: test, in: text)
            }
            guard let name else { return nil }
            let filter = Halted(test: test, name: name, why: "").pattern
            let file = try Self.component(Self.basename(counting.file))
            var counts: [Swift.Int] = []
            for _ in 0..<Self.processes {
                let run = try await self.run(scratch, skipping: [], only: filter)
                let outcome = Fleet::Fleet.Counted.Outcome.run(run.text, file: file, suite: counting.suite)
                counts += outcome.counted.filter { (counting.entries[$0.key] ?? $0.key) == result.key }.values
            }
            return counts.isEmpty ? nil : counts.sorted()[counts.count / 2]
        }
    }
#endif
