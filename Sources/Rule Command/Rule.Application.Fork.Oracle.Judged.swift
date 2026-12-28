#if Command
    import File_System
    import Product_Macro
    import Process
    import Rule
    import Rule_Composition
    import Rule_Fork
    import Rule_Sweep

    extension Rule.Application.Fork.Oracle {
        @Memberwise
        struct Judged: Sendable {
            let traits: [Swift.String]
            let laid: Laid
            let uncompiled: Swift.String?
            let gaps: [Rule::Rule.Fork.Oracle.Gap]
            let count: Rule::Rule.Fork.Oracle.Count
            let tally: Swift.String
            let failed: Swift.Int
            let shared: [Swift.String]
            let aside: [Swift.String]
            let builds: Swift.Int
        }
    }

    extension Rule.Application.Fork.Oracle.Judged {
        var said: Swift.String { traits.isEmpty ? "with the default traits" : "with \(traits.joined(separator: ", ")) on too" }
    }

    extension Rule.Application.Fork.Oracle {
        static func traits(
            of laid: Laid,
            at clone: Swift.String,
            beside checkout: Swift.String
        ) async throws(Rule::Rule.Error) -> (tried: [Swift.String], missing: [Swift.String]) {
            guard try await Rule.Application.Fork.declares(clone) else { return ([], []) }
            var texts: [Swift.String] = []
            for folder in laid.folders.sorted() { texts += try Rule.Application.Fork.Own.sources(of: clone, under: folder).map(\.text) }
            let theirs = Rule::Rule.Fork.Traits(dump: try await Rule.Application.Fork.dumped(clone), tests: texts)
            guard !theirs.tested.isEmpty else { return ([], []) }
            let ours = Rule::Rule.Fork.Traits(dump: try await Rule.Application.Fork.dumped(checkout)).declared
            return (theirs.tested.filter(ours.contains), theirs.tested.filter { !ours.contains($0) })
        }

        static func enable(_ traits: [Swift.String], in package: Swift.String) async throws(Rule::Rule.Error) {
            guard !traits.isEmpty else { return }
            let text = Rule::Rule.Fork.Traits(dump: try await Rule.Application.Fork.dumped(package)).enabling(traits)
            for entry in Rule.Application.Fork.Surface.entries(of: package) where entry.hasPrefix("Package") && entry.hasSuffix(".swift") {
                guard let manifest = Rule.CI.Command.text(atPath: "\(package)/\(entry)"), manifest.contains("traits") else { continue }
                try Rule.Application.Compose.write(manifest + text, at: "\(package)/\(entry)")
            }
        }

        func tried(
            _ subject: Rule::Rule.Fork.Oracle.Subject,
            _ checkout: Swift.String,
            work: Swift.String,
            with traits: (tried: [Swift.String], missing: [Swift.String])
        ) async throws(Rule::Rule.Error) -> [Judged] {
            guard !traits.tried.isEmpty else { return [] }
            do throws(Rule::Rule.Error) {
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
            _ subject: Rule::Rule.Fork.Oracle.Subject,
            _ checkout: Swift.String,
            work: Swift.String,
            traits: [Swift.String]
        ) async throws(Rule::Rule.Error) -> Judged? {
            do throws(Rule::Rule.Error) {
                return try await judge(subject, checkout, work: work, traits: traits)
            } catch {
                let clone = "\(work)/original-build"
                Rule.Application.Sweep.remove(clone)
                try await Rule.Application.Compose.blocking { () throws(Rule::Rule.Error) in
                    try Rule.Application.Fork.clone(subject.upstream, at: subject.matches, to: clone)
                }
                try await Self.enable(traits, in: clone)
                guard let uncompiled = try await Rule.Application.Fork.uncompiled(clone, log: "\(work)/logs/original-build.log") else { throw error }
                print("the original does not build with \(traits.joined(separator: ", ")) on, so its tests do not run that way: \(uncompiled)")
                return nil
            }
        }

        func judge(
            _ subject: Rule::Rule.Fork.Oracle.Subject,
            _ checkout: Swift.String,
            work: Swift.String,
            traits: [Swift.String] = []
        ) async throws(Rule::Rule.Error) -> Judged {
            let repository = subject.repository.description
            let upstream = subject.upstream
            let matches = subject.matches
            let package = "\(work)/package"
            let clone = "\(work)/upstream"
            let logs = "\(work)/logs"
            let report = "\(work)/xunit.xml"
            if !traits.isEmpty { print("the tests run once more, with the traits \(traits.joined(separator: ", ")) on") }
            let laid = try await Rule.Application.Compose.blocking { () throws(Rule::Rule.Error) in
                for stale in [logs, "\(work)/originals", report, report.replacing(".xml", with: "-swift-testing.xml")] {
                    Rule.Application.Sweep.remove(stale)
                }
                try Rule.Application.Compose.make(logs)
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
            let compiles = traits.isEmpty ? await Rule.Application.Fork.compiles(repository, matching: matches, comparison: comparison) : true
            let uncompiled = compiles ? nil : try await untouched.uncompiled()
            var targets = laid
            if let uncompiled {
                print(
                    "the original does not compile on \(Rule.Application.Compose.platformName) (\(uncompiled)), "
                        + "so its tests are judged as the fork's own copies of them, not as the original's"
                )
                try await Self.compare(laid.folders, of: clone, with: "\(checkout)")
                targets = try await Rule.Application.Compose.blocking { () throws(Rule::Rule.Error) in
                    try Self.lay("\(checkout)", as: laid, into: package)
                }
            }
            var gaps = traits.isEmpty ? Rule::Rule.Fork.Oracle.gaps(targets: targets.theirs, declared: targets.ours) : []
            let built = File.Directory(try Rule.Application.Compose.path(package))
            let roots = targets.roots(package: package, checkout: "\(checkout)", clone: clone)
            var compiled = try await Self.compile(built, at: package, roots: roots, tests: targets.folders, log: "\(logs)/build")
            var number = compiled.builds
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
                    number += compiled.builds
                }
            }
            gaps += compiled.gaps
            let aside = compiled.aside
            let run = try await Tested(in: built, report: report, logs: "\(logs)/", silence: silence)
            for failure in run.unpassed { Self.say(failure, in: run.texts) }
            let original = run.failures.isEmpty || uncompiled != nil || !traits.isEmpty ? nil : await original(of: repository, matching: matches)
            let listed = original?.failing ?? []
            var here: Swift.Set<Swift.String> = []
            if uncompiled == nil, !Rule::Rule.Fork.Oracle.gaps(failures: run.failures, failing: listed).fork.isEmpty {
                if let failing = await untouched.failing() {
                    here = failing
                } else if original != nil {
                    print("the original's tests do not run on \(Rule.Application.Compose.platformName), so the fork is judged by census's list alone")
                }
            }
            let known = listed.union(here)
            let unsteady = try await Self.loaded(run, in: package, against: &untouched, known: known, logs: logs, silence: silence, more: more, limit: limit)
            let alone = Rule::Rule.Fork.Oracle.Listing(tests: run.alone.tests.filter { !unsteady.tests.contains($0) })
            let failures = alone.unfailed(run.unpassed).map { Rule::Rule.Fork.Oracle.explained($0, in: run.texts) }
            let split = Rule::Rule.Fork.Oracle.gaps(failures: failures, failing: known)
            gaps += split.fork
            var shared: [Swift.String] = []
            for gap in split.upstream {
                let platform = Rule.Application.Compose.platformName
                let shown = listed.contains(gap.symbol) ? "census's list for \(platform)" : "the original run on this machine"
                shared.append("test fails at \(upstream) \(matches) too (\(shown)), so it is no gap of the fork: \(gap.symbol): \(gap.message)")
            }
            for line in shared { print(line) }
            gaps += run.gaps
            for test in run.apart.ended { print("ends the process of the tests, so it ran apart: \(test.suite).\(test.name)") }
            var ended = false
            if case .exited(let code) = run.whole.status { ended = Rule::Rule.Composition.Log.ended(exit: code, run.whole.text) }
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
            } else if failures.isEmpty, run.gaps.isEmpty, run.alone.tests.isEmpty, !ended {
                let line = Rule::Rule.Composition.Log.failure(in: run.whole.text) ?? "swift test ended \(run.whole.status) and reported no failed test"
                gaps.append(.init(kind: .run, message: line))
            }
            let theirs = try await Rule.Application.Compose.blocking { () throws(Rule::Rule.Error) in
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
                builds: number
            )
        }
    }
#endif
