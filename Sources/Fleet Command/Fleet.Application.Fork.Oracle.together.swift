#if Command
    import File_System
    import Fleet
    import Fleet_Fork
    import Fleet_Sweep

    extension Fleet.Application.Fork.Oracle {
        static func together(
            _ sought: Fleet::Fleet.Fork.Oracle.Listing,
            among group: Fleet::Fleet.Fork.Oracle.Listing,
            in package: Swift.String,
            against original: Swift.String,
            logs: Swift.String,
            silence: Swift.Int
        ) async throws(Fleet::Fleet.Error) -> (original: Fleet::Fleet.Fork.Oracle.Together, fork: Fleet::Fleet.Fork.Oracle.Together) {
            var theirs = Fleet::Fleet.Fork.Oracle.Together(group)
            var ours = Fleet::Fleet.Fork.Oracle.Together(group)
            for turn in Fleet::Fleet.Fork.Oracle.Together.turns where !theirs.isOver(for: sought) {
                try await Self.round(of: group, in: original, named: "\(logs)/together-original-\(turn)", into: &theirs, silence: silence)
            }
            guard sought.tests.contains(where: { theirs.failures(of: $0) > 0 }) else { return (theirs, ours) }
            for turn in Fleet::Fleet.Fork.Oracle.Together.turns where turn <= theirs.rounds {
                try await Self.round(of: group, in: package, named: "\(logs)/together-fork-\(turn)", into: &ours, silence: silence)
            }
            return (theirs, ours)
        }

        private static func round(
            of group: Fleet::Fleet.Fork.Oracle.Listing,
            in package: Swift.String,
            named name: Swift.String,
            into counted: inout Fleet::Fleet.Fork.Oracle.Together,
            silence: Swift.Int
        ) async throws(Fleet::Fleet.Error) {
            let directory = File.Directory(try Fleet.Application.Compose.path(package))
            var reports: [Swift.String] = []
            var spread: Swift.Set<Swift.String> = []
            var waiting = Swift.ArraySlice(zip(1..., group.tests))
            while !waiting.isEmpty {
                let part = waiting.prefix(16)
                waiting = waiting.dropFirst(16)
                let results = await withTaskGroup(of: Result<Whole, Fleet::Fleet.Error>.self) { tasks in
                    for (number, test) in part {
                        tasks.addTask {
                            do throws(Fleet::Fleet.Error) {
                                return .success(
                                    try await Whole(
                                        in: directory,
                                        report: "\(name)-\(number)",
                                        log: "\(name)-\(number).log",
                                        filters: ["--ignore-lock"] + Fleet::Fleet.Fork.Oracle.Listing(tests: [test]).filters,
                                        silence: silence,
                                        timeout: 600
                                    )
                                )
                            } catch {
                                return .failure(error)
                            }
                        }
                    }
                    var results: [Result<Whole, Fleet::Fleet.Error>] = []
                    for await result in tasks { results.append(result) }
                    return results
                }
                for result in results {
                    switch result {
                    case .success(let run):
                        reports += run.reports
                        spread.formUnion(run.spread)

                    case .failure(let error): throw error
                    }
                }
            }
            counted.take(reports: reports, spread: spread)
        }
    }
#endif
