#if Command
    import File_System
    import Rule
    import Rule_Fork
    import Rule_Sweep

    extension Rule.Application.Fork.Oracle {
        static func together(
            _ sought: Rule::Rule.Fork.Oracle.Listing,
            among group: Rule::Rule.Fork.Oracle.Listing,
            in package: Swift.String,
            against original: Swift.String,
            logs: Swift.String,
            silence: Swift.Int
        ) async throws(Rule::Rule.Error) -> (original: Rule::Rule.Fork.Oracle.Together, fork: Rule::Rule.Fork.Oracle.Together) {
            var theirs = Rule::Rule.Fork.Oracle.Together(group)
            var ours = Rule::Rule.Fork.Oracle.Together(group)
            for turn in Rule::Rule.Fork.Oracle.Together.turns where !theirs.isOver(for: sought) {
                try await Self.round(of: group, in: original, named: "\(logs)/together-original-\(turn)", into: &theirs, silence: silence)
            }
            guard sought.tests.contains(where: { theirs.failures(of: $0) > 0 }) else { return (theirs, ours) }
            for turn in Rule::Rule.Fork.Oracle.Together.turns where turn <= theirs.rounds {
                try await Self.round(of: group, in: package, named: "\(logs)/together-fork-\(turn)", into: &ours, silence: silence)
            }
            return (theirs, ours)
        }

        private static func round(
            of group: Rule::Rule.Fork.Oracle.Listing,
            in package: Swift.String,
            named name: Swift.String,
            into counted: inout Rule::Rule.Fork.Oracle.Together,
            silence: Swift.Int
        ) async throws(Rule::Rule.Error) {
            let directory = File.Directory(try Rule.Application.Compose.path(package))
            var reports: [Swift.String] = []
            var spread: Swift.Set<Swift.String> = []
            var waiting = Swift.ArraySlice(zip(1..., group.tests))
            while !waiting.isEmpty {
                let part = waiting.prefix(16)
                waiting = waiting.dropFirst(16)
                let results = await withTaskGroup(of: Result<Whole, Rule::Rule.Error>.self) { tasks in
                    for (number, test) in part {
                        tasks.addTask {
                            do throws(Rule::Rule.Error) {
                                return .success(
                                    try await Whole(
                                        in: directory,
                                        report: "\(name)-\(number)",
                                        log: "\(name)-\(number).log",
                                        filters: ["--ignore-lock"] + Rule::Rule.Fork.Oracle.Listing(tests: [test]).filters,
                                        silence: silence,
                                        timeout: 600
                                    )
                                )
                            } catch {
                                return .failure(error)
                            }
                        }
                    }
                    var results: [Result<Whole, Rule::Rule.Error>] = []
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
