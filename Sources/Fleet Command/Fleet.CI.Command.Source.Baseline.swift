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
            from address: Swift.String? = nil,
            waits: [Swift.UInt8] = [5, 10, 15]
        ) async throws(Fleet.Error) -> Swift.String? {
            let address = address ?? Self.address(of: repository)
            let parents = try await Self.again(waits: waits) { () async throws(Fleet.Error) in
                try await Self.scratch(for: "the parents of \(revision) of \(repository)") { root throws(Fleet.Error) in
                    try Self.parents(of: revision, from: address, at: root)
                }
            }
            guard let baseline = parents.first else { return nil }
            return baseline == revision ? nil : baseline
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
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(
                    .init(executable: "/usr/bin/env", arguments: ["git"] + arguments, stdout: .pipe, stderr: .pipe)
                )
            } catch {
                throw .filesystem("cannot run git for \(what): \(error)")
            }
            guard case .exited(0) = output.status else {
                let message = Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self)
                if Self.unreachable(message) { throw .unmeasured("git could not reach the remote for \(what): \(message)") }
                throw .filesystem("git did not give \(what): \(message)")
            }
            return Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self)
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
            _ body: @escaping @Sendable (Swift.String) throws(Fleet.Error) -> Value
        ) async throws(Fleet.Error) -> Value {
            let anchor: File.Path
            do throws(File.Path.Error) {
                anchor = try File.Path.Temporary.deterministic(prefix: "rule-source-baseline", key: "", suffix: "")
            } catch {
                throw .filesystem("cannot resolve a temporary directory: \(error)")
            }
            let directory: File.Directory
            do throws(File.Path.Temporary.Error) {
                directory = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-source-baseline-"))
            } catch {
                throw .filesystem("cannot mint a directory for \(what): \(error)")
            }
            defer {
                do throws(File.System.Delete.Error) {
                    if directory.stat.exists { try directory.delete.recursive() }
                } catch {}
            }
            let root = "\(directory.path)"
            return try await Fleet.Application.Compose.blocking { () throws(Fleet.Error) in try body(root) }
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
            preparing: @escaping Fleet.Application.Lint.Setting.Preparing = Fleet.Source.Application.prepare(subject:xcodeApplication:tools:swiftLint:linter:)
        ) -> Measuring {
            { package, commit throws(Fleet.Error) in
                let subject = try Fleet.Source.Workspace.subject(repository: repository, revision: commit, root: package)
                let application = Fleet.Source.Application(standing: standing)
                let preparation = try await preparing(application)(subject, xcodeApplication, tools, .published, linter)
                let measured = try await application.measure(subject: subject, bundle: bundle, preparation: preparation)
                let report: Fleet::Fleet.Source.Report
                do throws(JSON.Error) {
                    report = try .deserialize(JSON.parse(Swift.type(of: measured).serialize(measured).serialize(keys: .sorted)))
                } catch {
                    throw .configuration("baseline report serialization did not parse: \(error)")
                }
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
            let anchor: File.Path
            do throws(File.Path.Error) {
                anchor = try File.Path.Temporary.deterministic(prefix: "rule-source-baseline", key: "", suffix: "")
            } catch {
                throw .filesystem("cannot resolve a temporary directory: \(error)")
            }
            let directory: File.Directory
            do throws(File.Path.Temporary.Error) {
                directory = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-source-baseline-"))
            } catch {
                throw .filesystem("cannot mint a directory for the baseline checkout: \(error)")
            }
            defer {
                do throws(File.System.Delete.Error) {
                    if directory.stat.exists { try directory.delete.recursive() }
                } catch {}
            }
            let root = "\(directory.path)"
            try await Self.again { () async throws(Fleet.Error) in
                try await Fleet.Application.Compose.blocking { () throws(Fleet.Error) in
                    try Self.checkout(baseline, of: repository, from: address, at: root)
                }
            }
            let package = folder.isEmpty ? root : "\(root)/\(folder)"
            guard File(try Fleet.Application.Compose.path("\(package)/Package.swift")).stat.isFile else { return nil }
            try Self.link(dependenciesOf: head, into: package)
            do throws(Fleet.Error) {
                guard let commit = Git.Object.ID(rawValue: baseline) else {
                    throw .configuration("the baseline \(baseline) is not a commit")
                }
                return try await measuring(package, commit)
            } catch {
                return nil
            }
        }

        static func link(dependenciesOf head: Swift.String, into root: Swift.String) throws(Fleet.Error) {
            guard !head.isEmpty else { return }
            var sources: [Swift.String] = []
            var linked: Swift.Set<Swift.String> = []
            for directory in ["\(head)/.build/checkouts", "\(head)/.."] {
                let names: [Swift.String]
                do throws(Fleet.Error) { names = try Fleet.Application.Sweep.Graph.entries(of: directory) } catch { continue }
                for name in names.sorted() where !name.hasPrefix(".") {
                    let path = "\(directory)/\(name)"
                    let manifest: File.Path
                    do throws(Fleet.Error) { manifest = try Fleet.Application.Compose.path("\(path)/Package.swift") } catch { continue }
                    guard File.System.Stat.exists(at: manifest), linked.insert(name).inserted else { continue }
                    sources.append(path)
                }
            }
            guard !sources.isEmpty else { return }
            let checkouts = "\(root)/.build/checkouts"
            _ = try Self.run(["mkdir", "-p", checkouts], for: "the dependencies of \(head)")
            for source in sources {
                let name = source.split(separator: "/").last.map(Swift.String.init) ?? source
                _ = try Self.run(["ln", "-s", source, "\(checkouts)/\(name)"], for: "the dependencies of \(head)")
            }
        }

        private static func run(_ arguments: [Swift.String], for what: Swift.String) throws(Fleet.Error) -> Swift.String {
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: arguments, stdout: .pipe, stderr: .pipe))
            } catch {
                throw .filesystem("cannot link \(what): \(error)")
            }
            guard case .exited(0) = output.status else {
                throw .filesystem("cannot link \(what): \(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self))")
            }
            return Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self)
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
