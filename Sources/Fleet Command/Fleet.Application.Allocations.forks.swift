#if Command
    import Byte
    import Console
    import File_System
    import Git
    import Fleet
    import Fleet_Composition
    import Fleet_Counted
    import Fleet_Sweep
    internal import NIST_FIPS_180

    extension Fleet.Application.Allocations {
        static let forks = "rule-forks"

        func baseline(of countings: [Counting], source: Source) async -> Fleet::Fleet.Counted.Baseline? {
            var stated = "the origin of the checkout cannot be read"
            do throws(Fleet::Fleet.Error) {
                guard let repository = try await Fleet.Application.origin(of: source.folder).flatMap(Fleet::Fleet.Repository.Slug.init(remote:)),
                    !inventory.isEmpty || "\(repository)".hasPrefix("\(Self.forks)/")
                else { return nil }
                stated = "rule.codes' inventory cannot be read"
                guard let row = try await Fleet.Inventory.obtain(inventory)["\(repository)"], row.kind == "fork" else { return nil }
                guard let upstream = row.upstream, let commit = row.baseline else {
                    return .init(commit: nil, unavailable: "rule.codes' inventory states no upstream and baseline of \(repository)")
                }
                stated = "the original at \(commit) cannot be counted"
                return try await original(of: upstream, at: commit, beside: countings, source: source).aliased()
            } catch {
                let reason = "\(stated): \(error)"
                Console.Output.error("rule codes allocations: \(reason)\n")
                return .init(commit: nil, unavailable: reason)
            }
        }

        private func original(
            of upstream: Swift.String,
            at commit: Swift.String,
            beside countings: [Counting],
            source: Source
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Counted.Baseline {
            let object = Git::Git.Object.ID(rawValue: commit)
            let name = Fleet::Fleet.Counted.Scratch.identity(of: upstream)
            let fork = source.folder
            let folder = baselines.isEmpty ? "\(build)/baselines" : baselines
            let kept = "\(folder)/\(name)-\(commit)-\(try await key(countings, source: source)).json"
            if let text = Fleet.CI.Command.text(atPath: kept), let found = Fleet::Fleet.Counted.Baseline(kept: text, commit: object) {
                return found
            }
            let checkout = "\(build)/originals/\(name)"
            try Fleet.Application.Fork.fetch(upstream, commit: commit, to: checkout)
            var (read, originals) = try gathered(at: try Fleet.Application.Rename.resolved(checkout).description, written: fork)
            let targets = Swift.Set(countings.map(\.library.target))
            originals = originals.filter { targets.contains($0.library.target) }
            let settled = try await settled(&originals, source: read, scratch: "\(build)/comparisons")
            guard case .ran = settled else {
                let reason = "the original at \(commit) does not build or run here" + (settled.cause.map { ": \($0)" } ?? "")
                Console.Output.error("rule codes allocations: \(reason)\n")
                return .init(commit: object, unavailable: reason)
            }
            var found = Fleet::Fleet.Counted.Baseline(commit: object)
            for counting in originals {
                let target = counting.library.target
                for (declaration, reason, _) in counting.uncounted {
                    found.reasons[.init(target: target, call: declaration)] = reason
                }
                for declaration in counting.absent {
                    found.reasons[.init(target: target, call: declaration)] = "not on this platform"
                }
                for result in counting.results {
                    found.counts[.init(target: target, call: result.call)] = result.count
                }
            }
            try Self.create(folder)
            try Fleet.Application.Compose.write(found.kept + "\n", at: kept)
            return found
        }

        func key(_ countings: [Counting], source: Source) async throws(Fleet::Fleet.Error) -> Swift.String {
            let version = try await Fleet.Application.Sweep.Lint.run(["swift", "--version"])
            var parts = [
                version.out,
                Fleet.Application.Sweep.Measuring.check(.allocations, [Fleet.Application.Compose.platformName]),
                limit.argument,
            ]
            let root = source.folder
            var files = countings.flatMap(\.written).sorted()
            let values = "\(root)/\(Fleet::Fleet.Counted.values)"
            if File(try Fleet.Application.Compose.path(values)).stat.isFile { files.append(values) }
            for file in files {
                parts.append(Self.basename(file))
                parts.append(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file)))
            }
            let digest = NIST.FIPS.`180`.SHA256.digest(parts.joined(separator: "\u{0}").utf8.map(Byte.init(_:))).hex
            return Swift.String(digest.prefix(16))
        }
    }
#endif
