#if Command
    import File_System
    import Product_Macro
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Fleet_Sweep

    extension Fleet.Application.Fork.Oracle {
        @Memberwise
        struct Judged: Sendable {
            let traits: [Swift.String]
            let laid: Laid
            let uncompiled: Swift.String?
            let gaps: [Fleet::Fleet.Fork.Oracle.Gap]
            let count: Fleet::Fleet.Fork.Oracle.Count
            let tally: Swift.String
            let failed: Swift.Int
            let shared: [Swift.String]
            let aside: [Swift.String]
            let builds: [Swift.String]
        }
    }

    extension Fleet.Application.Fork.Oracle.Judged {
        var said: Swift.String { traits.isEmpty ? "with the default traits" : "with \(traits.joined(separator: ", ")) on too" }
    }

    extension Fleet.Application.Fork.Oracle {
        static func traits(
            of laid: Laid,
            at clone: Swift.String,
            beside checkout: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (tried: [Swift.String], missing: [Swift.String]) {
            guard try await Fleet.Application.Fork.declares(clone) else { return ([], []) }
            var texts: [Swift.String] = []
            for folder in laid.folders.sorted() { texts += try Fleet.Application.Fork.Own.sources(of: clone, under: folder).map(\.text) }
            let theirs = Fleet::Fleet.Fork.Traits(dump: try await Fleet.Application.Fork.dumped(clone), tests: texts)
            guard !theirs.tested.isEmpty else { return ([], []) }
            let ours = Fleet::Fleet.Fork.Traits(dump: try await Fleet.Application.Fork.dumped(checkout)).declared
            return (theirs.tested.filter(ours.contains), theirs.tested.filter { !ours.contains($0) })
        }

        static func enable(_ traits: [Swift.String], in package: Swift.String) async throws(Fleet::Fleet.Error) {
            guard !traits.isEmpty else { return }
            let text = Fleet::Fleet.Fork.Traits(dump: try await Fleet.Application.Fork.dumped(package)).enabling(traits)
            for entry in Fleet.Application.Fork.Surface.entries(of: package) where entry.hasPrefix("Package") && entry.hasSuffix(".swift") {
                guard let manifest = Fleet.CI.Command.text(atPath: "\(package)/\(entry)"), manifest.contains("traits") else { continue }
                try Fleet.Application.Compose.write(manifest + text, at: "\(package)/\(entry)")
            }
        }

        func tried(
            _ subject: Fleet::Fleet.Fork.Oracle.Subject,
            _ checkout: Swift.String,
            work: Swift.String,
            with traits: (tried: [Swift.String], missing: [Swift.String])
        ) async throws(Fleet::Fleet.Error) -> [Judged] {
            guard !traits.tried.isEmpty else { return [] }
            do throws(Fleet::Fleet.Error) {
                if let all = try await attempt(subject, checkout, work: "\(work)/traits", traits: traits.tried) { return [all] }
            } catch {
                guard traits.tried.count > 1 else { throw error }
                print("the tests do not run with \(traits.tried.joined(separator: ", ")) on together, so each runs by itself: \(error)")
            }
            guard traits.tried.count > 1 else { return [] }
            var judged: [Judged] = []
            for trait in traits.tried {
                if let one = try await attempt(subject, checkout, work: "\(work)/trait-\(trait)", traits: [trait]) { judged.append(one) }
            }
            return judged
        }

        private func attempt(
            _ subject: Fleet::Fleet.Fork.Oracle.Subject,
            _ checkout: Swift.String,
            work: Swift.String,
            traits: [Swift.String]
        ) async throws(Fleet::Fleet.Error) -> Judged? {
            do throws(Fleet::Fleet.Error) {
                return try await judge(subject, checkout, work: work, traits: traits)
            } catch {
                let clone = "\(work)/original-build"
                try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                    try Fleet.Application.Fork.clone(subject.upstream, at: subject.matches, to: clone)
                }
                try await Self.enable(traits, in: clone)
                guard let uncompiled = try await Fleet.Application.Fork.uncompiled(clone, log: "\(work)/logs/original-build.log") else { throw error }
                print("the original does not build with \(traits.joined(separator: ", ")) on, so its tests do not run that way: \(uncompiled)")
                return nil
            }
        }

        func judge(
            _ subject: Fleet::Fleet.Fork.Oracle.Subject,
            _ checkout: Swift.String,
            work: Swift.String,
            traits: [Swift.String] = []
        ) async throws(Fleet::Fleet.Error) -> Judged {
            let repository = subject.repository.description
            let upstream = subject.upstream
            let matches = subject.matches
            let package = "\(work)/package"
            let clone = "\(work)/upstream"
            let logs = "\(work)/logs"
            let report = "\(work)/xunit"
            if !traits.isEmpty { print("the tests run once more, with the traits \(traits.joined(separator: ", ")) on") }
            let laid = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                for stale in [logs, "\(work)/originals"] { Fleet.Application.Sweep.remove(stale) }
                try Fleet.Application.Compose.make(logs)
                return try Self.lay("\(checkout)", with: upstream, at: matches, clone: clone, into: package)
            }
            try await Self.enable(traits, in: package)
            var untouched = Untouched(
                upstream: upstream,
                version: matches,
                checkout: "\(checkout)",
                targets: laid.theirs,
                folders: laid.folders,
                directory: "\(work)/original",
                logs: logs,
                silence: silence,
                traits: traits
            )
            let compiles = traits.isEmpty ? await Fleet.Application.Fork.compiles(repository, matching: matches, comparison: comparison) : true
            let uncompiled = compiles ? nil : try await untouched.uncompiled()
            var targets = laid
            if let uncompiled {
                print(
                    "the original does not compile on \(Fleet.Application.Compose.platformName) (\(uncompiled)), "
                        + "so its tests are judged as the fork's own copies of them, not as the original's"
                )
                try await Self.compare(laid.folders, of: clone, with: "\(checkout)")
                targets = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                    try Self.lay("\(checkout)", as: laid, into: package)
                }
            }
            var gaps = traits.isEmpty ? Fleet::Fleet.Fork.Oracle.gaps(targets: targets.theirs, declared: targets.ours) : []
            let built = File.Directory(try Fleet.Application.Compose.path(package))
            let roots = targets.roots(package: package, checkout: "\(checkout)", clone: clone)
            var compiled = try await Self.compile(built, at: package, roots: roots, tests: targets.folders, log: "\(logs)/build")
            var builds = compiled.builds
            if uncompiled == nil, !compiled.aside.isEmpty, let theirs = await untouched.uncompiledTests() {
                let replaced = try await Self.replace(
                    compiled.aside,
                    uncompiled: theirs,
                    in: package,
                    from: "\(checkout)",
                    originals: "\(work)/originals"
                )
                if !replaced.isEmpty {
                    compiled = try await Self.compile(built, at: package, roots: roots, tests: targets.folders, log: "\(logs)/build-replaced")
                    builds += compiled.builds
                }
            }
            gaps += compiled.gaps
            let aside = compiled.aside
            let run = try await Tested(in: built, report: report, logs: "\(logs)/", silence: silence)
            for failure in run.unpassed { Self.say(failure, in: run.texts) }
            let original = run.failures.isEmpty || uncompiled != nil || !traits.isEmpty ? nil : await original(of: repository, matching: matches)
            let listed = original?.failing ?? []
            var here: Swift.Set<Swift.String> = []
            if uncompiled == nil, !Fleet::Fleet.Fork.Oracle.gaps(failures: run.failures, failing: listed).fork.isEmpty {
                if let failing = await untouched.failing() {
                    here = failing
                } else if original != nil {
                    print("the original's tests do not run on \(Fleet.Application.Compose.platformName), so the fork is judged by census's list alone")
                }
            }
            let known = listed.union(here)
            let unsteady = try await Self.loaded(run, in: package, against: &untouched, known: known, logs: logs, silence: silence, more: more, limit: limit)
            let alone = Fleet::Fleet.Fork.Oracle.Listing(tests: run.alone.tests.filter { !unsteady.tests.contains($0) })
            let failures = run.unmeasured.unfailed(alone.unfailed(run.unpassed)).map { Fleet::Fleet.Fork.Oracle.explained($0, in: run.texts) }
            let split = Fleet::Fleet.Fork.Oracle.gaps(failures: failures, failing: known)
            gaps += split.fork
            var shared: [Swift.String] = []
            for gap in split.upstream {
                let platform = Fleet.Application.Compose.platformName
                let shown = listed.contains(gap.symbol) ? "census's list for \(platform)" : "the original run on this machine"
                shared.append("test fails at \(upstream) \(matches) too (\(shown)), so it is no gap of the fork: \(gap.symbol): \(gap.message)")
            }
            for line in shared { print(line) }
            for test in run.unmeasured.tests {
                print("test could not be measured, for its times spread too far each time it ran by itself, so it is no gap: \(test)")
            }
            gaps += run.gaps
            for test in run.apart.ended { print("ends the process of the tests, so it ran apart: \(test.suite).\(test.name)") }
            var ended = false
            if case .exited(let code) = run.whole.status { ended = Fleet::Fleet.Composition.Log.ended(exit: code, run.whole.text) }
            if let names = run.whole.hung, run.whole.hang == nil {
                let hung = names.isEmpty ? "tests that cannot be told" : names.joined(separator: ", ")
                print("the Swift Testing half ran one test at a time, because with its tests beside each other these hung: \(hung)")
                var isShared = false
                if uncompiled == nil { isShared = await untouched.hangs() }
                if isShared {
                    print("the original's Swift Testing tests hang beside each other too, so it is no gap of the fork")
                } else {
                    gaps.append(.init(kind: .run, message: "these tests hang beside each other, where the original's do not: \(hung)"))
                }
            }
            if let hang = run.whole.hang {
                gaps.append(.init(kind: .run, message: hang.message))
            } else if failures.isEmpty, run.gaps.isEmpty, run.alone.tests.isEmpty, run.unmeasured.tests.isEmpty, !ended {
                let line = Fleet::Fleet.Composition.Log.failure(in: run.whole.text) ?? "swift test ended \(run.whole.status) and reported no failed test"
                gaps.append(.init(kind: .run, message: line))
            }
            let theirs = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                var names = laid.theirs
                for folder in laid.folders.sorted() { names += try Self.classes(in: "\(clone)/\(folder)") }
                return names
            }
            let extended = try await Tested.extended(run.listing, of: laid.theirs, beside: laid.ours, in: package, logs: logs)
            let suffix = traits.isEmpty ? "" : " (with the traits \(traits.joined(separator: ", ")) on)"
            return Judged(
                traits: traits,
                laid: laid,
                uncompiled: uncompiled,
                gaps: gaps.map { gap in
                    var gap = gap
                    gap.message += suffix
                    return gap
                },
                count: .init(reports: run.reports, ended: run.apart.ended, upstream: theirs, extended: extended),
                tally: run.listing.tally(of: theirs, reports: run.reports, ended: run.apart.ended, failures: failures, alone: alone, extended: extended),
                failed: failures.count,
                shared: shared,
                aside: aside.map(\.file),
                builds: builds
            )
        }
    }
#endif
