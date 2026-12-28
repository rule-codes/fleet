#if Command
    import File_System
    import Fleet
    import Fleet_Fork
    import Fleet_Sweep

    extension Fleet.Application.Fork.Oracle {
        static func loaded(
            _ run: Tested,
            in package: Swift.String,
            against untouched: inout Untouched,
            known: Swift.Set<Swift.String>,
            logs: Swift.String,
            silence: Swift.Int,
            more: Swift.Int,
            limit: Swift.Duration
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Fork.Oracle.Listing {
            let measured = Swift.Set(run.measured.tests)
            for test in run.alone.tests where measured.contains(test) {
                print("test failed for the spread of its times alone, and passed when run by itself: \(test)")
            }
            var theirs = Fleet::Fleet.Fork.Oracle.Load(.init(tests: run.alone.tests.filter { !measured.contains($0) }))
            var held = Swift.ArraySlice(untouched.wholes)
            while !theirs.isOver, let whole = await untouched.whole(after: &held) {
                theirs.take(reports: whole.reports, spread: whole.spread)
            }
            for test in theirs.failed.tests {
                print("test fails beside the other tests in the original too, and passes alone, so it is no gap: \(test)")
            }
            var ours = Fleet::Fleet.Fork.Oracle.Load(theirs.pending)
            var texts: [Swift.String] = []
            while !ours.isOver {
                let name = "\(logs)/again-\(texts.count + 1)"
                let whole = try await Whole(
                    in: File.Directory(try Fleet.Application.Compose.path(package)),
                    report: name,
                    log: "\(name).log",
                    silence: silence
                )
                ours.take(reports: whole.reports, spread: whole.spread, isLossFailure: true)
                texts.append(whole.text)
            }
            var shared: Swift.Set<Swift.String> = []
            var rounds: Swift.Int = 0
            let group = Fleet::Fleet.Fork.Oracle.Listing(tests: run.alone.tests.filter { !measured.contains($0) })
            if theirs.runs > 0, !ours.failed.tests.isEmpty, group.tests.count > 1 {
                let counted = try await Self.together(
                    ours.failed,
                    among: group,
                    in: package,
                    against: untouched.directory,
                    logs: logs,
                    silence: silence
                )
                rounds = counted.original.rounds
                for test in ours.failed.tests where counted.original.failures(of: test) > 0 {
                    shared.insert(test)
                    print(
                        "test fails beside the other failed tests in the original too, each in its own process, so it is no gap: "
                            + "\(test): the original failed \(counted.original.failures(of: test)) of \(rounds) rounds together, "
                            + "the fork \(counted.fork.failures(of: test)) of \(counted.fork.rounds)"
                    )
                }
            }
            let unknown = ours.failures.filter { !known.contains("\($0.suite).\($0.name)") }
            let sought = Fleet::Fleet.Fork.Oracle.Listing(tests: ours.failed.tests.filter { !shared.contains($0) }).failed(unknown)
            let clock = Swift.ContinuousClock()
            let started = clock.now
            var last: Swift.Duration = .zero
            var isLate = false
            while theirs.runs > 0, !theirs.isOver(for: sought, more: more) {
                let before = clock.now
                isLate = Fleet::Fleet.Fork.Oracle.Load.isLate(spent: started.duration(to: before), last: last, limit: limit)
                guard !isLate, let whole = await untouched.whole(after: &held) else { break }
                theirs.take(reports: whole.reports, spread: whole.spread)
                last = before.duration(to: clock.now)
            }
            for test in sought.tests where theirs.failed.tests.contains(test) {
                shared.insert(test)
                print(
                    "test fails beside the other tests in the original too, and passes alone, so it is no gap: "
                        + "\(test): \(Fleet::Fleet.Fork.Oracle.Load.counts(of: test, fork: ours, original: theirs))"
                )
            }
            for test in ours.pending.tests + ours.failed.tests where !shared.contains(test) {
                let isGap = ours.failed.tests.contains(test)
                let alongside = isGap && rounds > 0 ? ", and 0 of \(rounds) rounds beside the other failed tests" : ""
                let late = isLate && sought.tests.contains(test) ? ", where the time limit ended the runs of the original" : ""
                print(
                    (isGap ? "test fails beside the other tests again, so it is a gap though it passes alone: " : "test failed beside the other tests once, and never again: ")
                        + "\(test): \(Fleet::Fleet.Fork.Oracle.Load.counts(of: test, fork: ours, original: theirs))\(alongside)\(late)"
                )
            }
            let gaps = Fleet::Fleet.Fork.Oracle.Listing(tests: ours.failed.tests.filter { !shared.contains($0) })
            for failure in ours.failures where !gaps.failed([failure]).tests.isEmpty { Self.say(failure, in: texts) }
            return gaps
        }

        static func say(_ failure: Fleet::Fleet.Sweep.XUnit.Failure, in texts: [Swift.String]) {
            for error in Fleet::Fleet.Fork.Oracle.errors(of: failure, in: texts) { print("  \(failure.suite).\(failure.name) says: \(error)") }
        }
    }
#endif
