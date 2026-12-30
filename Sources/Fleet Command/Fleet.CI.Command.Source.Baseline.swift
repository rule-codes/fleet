#if Command
    import File_System
    import Git
    import JSON
    import Process
    import Fleet
    import Fleet_Source
    import Fleet_Source_Policy
    import Fleet_Source_Workspace
    import Source_Report

    extension Fleet.CI.Command.Source {
        enum Baseline {}
    }

    extension Fleet.CI.Command.Source.Baseline {
        static func revision(
            for revision: Swift.String,
            of repository: Fleet::Fleet.Repository.Slug,
            from address: Swift.String,
            waits: [Swift.UInt8] = [5, 10, 15]
        ) async throws(Fleet.Error) -> Swift.String? {
            try await Self.again(waits: waits) { () async throws(Fleet.Error) in
                try await Self.scratch(for: "the parents of \(revision) of \(repository)") { root async throws(Fleet.Error) in
                    try await Fleet.Application.Compose.blocking { () throws(Fleet.Error) in try Self.parents(of: revision, from: address, at: root) }
                }
            }.first
        }

        static func address(of repository: Fleet::Fleet.Repository.Slug) -> Swift.String {
            "https://github.com/\(repository).git"
        }

        static func parents(of revision: Swift.String, from address: Swift.String, at root: Swift.String) throws(Fleet.Error) -> [Swift.String] {
            let what = "the parents of \(revision)"
            _ = try Self.git(["init", "--quiet", root], for: what)
            _ = try Self.git(["-C", root, "fetch", "--quiet", "--depth", "1", "--filter=tree:0", address, revision], for: what)
            let commit = try Self.git(["-C", root, "cat-file", "commit", revision], for: what)
            return commit.split(separator: "\n", omittingEmptySubsequences: false)
                .prefix { !$0.isEmpty }
                .filter { $0.hasPrefix("parent ") }
                .map { Swift.String($0.dropFirst("parent ".count)) }
        }

        private static func git(_ arguments: [Swift.String], for what: Swift.String) throws(Fleet.Error) -> Swift.String {
            let output = try Fleet.Error.naming("cannot run git for \(what)") { () throws(Process.Error) in
                try Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: ["git"] + arguments, stdout: .pipe, stderr: .pipe))
            }
            guard case .exited(0) = output.status else {
                if Self.unreachable(output.error) { throw .unmeasured("git could not reach the remote for \(what): \(output.error)") }
                throw .filesystem("git did not give \(what): \(output.error)")
            }
            return output.output
        }

        static func unreachable(_ said: Swift.String) -> Swift.Bool {
            ["unable to access", "Could not resolve host", "timed out", "RPC failed", "early EOF", "Connection reset", "Connection refused"]
                .contains { said.contains($0) }
        }

        static func again<Value: Swift.Sendable>(
            waits: [Swift.UInt8] = [5, 10, 15],
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock(),
            _ body: () async throws(Fleet.Error) -> Value
        ) async throws(Fleet.Error) -> Value {
            var left = waits[...]
            while true {
                do throws(Fleet.Error) {
                    return try await body()
                } catch {
                    guard case .unmeasured(let message) = error else { throw error }
                    guard let wait = left.popFirst() else { throw .unmeasured("\(message) (\(waits.count + 1) attempts)") }
                    do { try await clock.sleep(for: .seconds(wait)) } catch {}
                }
            }
        }

        private static func scratch<Value: Swift.Sendable>(
            for what: Swift.String,
            _ body: (Swift.String) async throws(Fleet.Error) -> Value
        ) async throws(Fleet.Error) -> Value {
            let anchor = try Fleet.Error.naming("cannot resolve a temporary directory") { () throws(File.Path.Error) in
                try File.Path.Temporary.deterministic(prefix: "rule-source-baseline", key: "", suffix: "")
            }
            let place = try Fleet.Error.naming("cannot mint a directory for \(what)") { () throws(File.Path.Temporary.Error) in
                try File.Path.Temporary.sibling(of: anchor, prefix: "rule-source-baseline-")
            }
            defer { Fleet.Application.Sweep.remove("\(place)") }
            return try await body("\(place)")
        }

        typealias Measuring = @Sendable (_ package: Swift.String, _ commit: Git.Object.ID) async throws(Fleet.Error) -> [Swift.String: Swift.Int]?

        static func counts(
            of repository: Fleet::Fleet.Repository.Slug,
            under folder: Swift.String,
            at baseline: Swift.String,
            head: Swift.String,
            measurer: Swift.String,
            tools: File.Directory?,
            from address: Swift.String,
            measuring: Measuring
        ) async throws(Fleet.Error) -> [Swift.String: Swift.Int]? {
            if let kept = Fleet.CI.Command.Source.Record.counts(of: repository, under: folder, at: baseline, measurer: measurer, in: tools) {
                return kept
            }
            guard let measured = try await Self.measure(repository, under: folder, at: baseline, head: head, from: address, by: measuring) else { return nil }
            Fleet.CI.Command.Source.Record.keep(measured, of: repository, under: folder, at: baseline, measurer: measurer, in: tools)
            return measured
        }

        static func measuring(
            _ repository: Fleet::Fleet.Repository.Slug,
            bundle: Fleet.Source.Bundle,
            xcodeApplication: Swift.String?,
            tools: File.Directory?,
            linter: Fleet.Source.Application.Executable,
            standing: Fleet.Repository.Standing?,
            preparing: @escaping Fleet.Application.Lint.Setting.Preparing
        ) -> Measuring {
            { package, commit throws(Fleet.Error) in
                let subject = try Fleet.Source.Workspace.subject(repository: repository, revision: commit, root: package)
                let application = Fleet.Source.Application(standing: standing)
                let preparation = try await preparing(application)(subject, xcodeApplication, tools, .published, linter)
                let measured = try await application.measure(subject: subject, bundle: bundle, preparation: preparation)
                let bytes = try Fleet::Fleet.Error.naming("source report is not written as JSON", as: Fleet::Fleet.Error.configuration) { () throws(JSON.Error) in
                    try Swift.type(of: measured).serialize(measured).serialize(keys: .sorted)
                }
                let report = try Fleet.Application.Lint.parsed(bytes)
                if case .unmeasured = Fleet::Fleet.Source.Report.Status(report, expected: report.commitment) { return nil }
                return Fleet.CI.Command.Source.Ratchet.counts(report)
            }
        }

        private static func measure(
            _ repository: Fleet::Fleet.Repository.Slug,
            under folder: Swift.String,
            at baseline: Swift.String,
            head: Swift.String,
            from address: Swift.String,
            by measuring: Measuring
        ) async throws(Fleet.Error) -> [Swift.String: Swift.Int]? {
            try await Self.scratch(for: "the baseline checkout") { root async throws(Fleet.Error) in
                try await Self.again { () async throws(Fleet.Error) in
                    try await Fleet.Application.Compose.blocking { () throws(Fleet.Error) in
                        try Self.checkout(baseline, of: repository, from: address, at: root)
                    }
                }
                let package = folder.isEmpty ? root : "\(root)/\(folder)"
                guard File(try Fleet.Application.Compose.path("\(package)/Package.swift")).stat.isFile, let commit = Git.Object.ID(rawValue: baseline) else { return nil }
                try Self.link(dependenciesOf: head, into: package)
                do throws(Fleet.Error) { return try await measuring(package, commit) } catch { return nil }
            }
        }

        static func link(dependenciesOf head: Swift.String, into root: Swift.String) throws(Fleet.Error) {
            guard !head.isEmpty else { return }
            var sources: [(name: Swift.String, path: Swift.String)] = []
            var linked: Swift.Set<Swift.String> = []
            for directory in ["\(head)/.build/checkouts", "\(head)/.."] {
                do throws(Fleet.Error) {
                    for name in try Fleet.Application.Sweep.Graph.entries(of: directory).sorted() where !name.hasPrefix(".") {
                        let path = "\(directory)/\(name)"
                        guard File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(path)/Package.swift")), linked.insert(name).inserted else { continue }
                        sources.append((name, path))
                    }
                } catch {}
            }
            guard !sources.isEmpty else { return }
            let checkouts = "\(root)/.build/checkouts"
            try Self.run(["mkdir", "-p", checkouts], for: "the dependencies of \(head)")
            for source in sources {
                try Self.run(["ln", "-s", source.path, "\(checkouts)/\(source.name)"], for: "the dependencies of \(head)")
            }
        }

        private static func run(_ arguments: [Swift.String], for what: Swift.String) throws(Fleet.Error) {
            let output = try Fleet.Error.naming("cannot link \(what)") { () throws(Process.Error) in
                try Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: arguments, stdout: .pipe, stderr: .pipe))
            }
            guard case .exited(0) = output.status else { throw .filesystem("cannot link \(what): \(output.error)") }
        }

        private static func checkout(
            _ baseline: Swift.String,
            of repository: Fleet::Fleet.Repository.Slug,
            from address: Swift.String,
            at root: Swift.String
        ) throws(Fleet.Error) {
            for arguments in [
                ["init", "--quiet", root],
                ["-C", root, "fetch", "--quiet", "--depth", "1", address, baseline],
                ["-C", root, "checkout", "--quiet", "--detach", baseline],
            ] {
                _ = try Self.git(arguments, for: "baseline \(baseline) of \(repository)")
            }
        }

        static func overruns(
            repository: Fleet::Fleet.Repository.Slug,
            folder: Swift.String,
            revision: Swift.String,
            head: Swift.String,
            counts: [Swift.String: Swift.Int],
            measurer: Swift.String,
            tools: File.Directory?,
            from address: Swift.String? = nil,
            measuring: Measuring
        ) async throws(Fleet.Error) -> (failing: [Swift.String], notes: [Swift.String]) {
            let named = folder.isEmpty ? "\(repository)" : "\(repository)/\(folder)"
            let address = address ?? Self.address(of: repository)
            guard let baseline = try await Self.revision(for: revision, of: repository, from: address) else {
                return ([], ["ratchet: \(named) has no earlier commit to compare with"])
            }
            guard
                let before = try await Self.counts(
                    of: repository,
                    under: folder,
                    at: baseline,
                    head: head,
                    measurer: measurer,
                    tools: tools,
                    from: address,
                    measuring: measuring
                )
            else {
                return ([], ["ratchet: baseline \(baseline.prefix(7)) of \(named) could not be measured; nothing was compared"])
            }
            let failing = Fleet.CI.Command.Source.Ratchet.overruns(
                repository: named,
                counts: counts,
                baseline: before,
                at: baseline
            )
            return (failing, failing.isEmpty ? ["ratchet: no rule has more findings than at \(baseline.prefix(7))"] : [])
        }
    }
#endif
