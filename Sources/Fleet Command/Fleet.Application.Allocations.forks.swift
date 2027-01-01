#if Command
    internal import Source
    internal import Source_Swift
    import Byte
    import Console
    import File_System
    import Git
    import Fleet
    import Fleet_Composition
    import Fleet_Counted
    import Fleet_Fork
    import Benchmark
    import Benchmark_Suite
    import Fleet_Sweep
    internal import NIST_FIPS_180

    extension Fleet.Application.Allocations {
        static let forks = "rule-forks"

        static let comparisons = "comparisons"

        func upstream(of source: Source, beside countings: [Counting]) async -> Upstream? {
            var stated = "the origin of the checkout cannot be read"
            do throws(Fleet::Fleet.Error) {
                guard let repository = try await Fleet.Application.origin(of: source.folder).flatMap(Fleet::Fleet.Repository.Slug.init(remote:)),
                    !inventory.isEmpty || "\(repository)".hasPrefix("\(Self.forks)/")
                else { return nil }
                stated = "rule.codes' inventory cannot be read"
                guard let row = try await Fleet.Inventory.obtain(inventory)["\(repository)"], row.kind == "fork" else { return nil }
                guard let upstream = row.upstream, let commit = row.baseline else {
                    return .unavailable(.init(commit: nil, unavailable: "rule.codes' inventory states no upstream and baseline of \(repository)"))
                }
                stated = "the original at \(commit) cannot be counted"
                let name = Benchmark.Suite.Package.identity(of: upstream)
                let checkout = "\(build)/originals/\(name)"
                try Fleet.Application.Fork.fetch(upstream, commit: commit, to: checkout)
                let folder = try Fleet.Application.Rename.resolved(checkout).description
                let targets = Swift.Set(countings.map(\.library.target))
                var (read, originals) = try gathered(at: folder, written: source.folder)
                if !targets.isSubset(of: originals.map(\.library.target)) {
                    (read, originals) = try gathered(at: folder, written: source.folder, evaluated: try await Self.evaluated(at: folder))
                }
                return .fetched(.init(commit: commit, name: name, source: read, countings: originals.filter { targets.contains($0.library.target) }))
            } catch {
                return .unavailable(Self.unavailable("\(stated): \(error)", commit: nil))
            }
        }

        static func evaluated(at folder: Swift.String) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Counted.Manifest {
            let written = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(folder)/Package.swift"))
            let dump = try await Fleet.Application.Sweep.Lint.run(["swift", "package", "--package-path", folder, "dump-package"])
            guard dump.code == 0, let manifest = Fleet::Fleet.Counted.Manifest(evaluated: dump.out, written: written) else {
                throw .configuration("SwiftPM cannot read its manifest: \(Benchmark.Suite.Outcome.cause([dump.err]) ?? "it ended with \(dump.code)")")
            }
            return manifest
        }

        func accepted(of source: Source) async -> Fleet::Fleet.Fork.Accepted {
            do throws(Fleet::Fleet.Error) {
                guard let repository = try await Fleet.Application.origin(of: source.folder).flatMap(Fleet::Fleet.Repository.Slug.init(remote:)) else {
                    return .init()
                }
                return try await Fleet.Application.Fork.accepted(of: repository, inventory: inventory)
            } catch {
                Console.Output.error("rule codes allocations: no accepted difference counts, because rule.codes' inventory cannot be read: \(error)\n")
                return .init()
            }
        }

        private static func unavailable(_ reason: Swift.String, commit: Swift.String?) -> Fleet::Fleet.Counted.Baseline {
            Console.Output.error("rule codes allocations: \(reason)\n")
            return .init(commit: commit.flatMap { Git::Git.Object.ID(rawValue: $0) }, unavailable: reason)
        }

        func baseline(of countings: inout [Counting], source: Source, scratch: Swift.String, from upstream: Upstream) async -> Fleet::Fleet.Counted.Baseline {
            guard case .fetched(var original) = upstream else {
                if case .unavailable(let baseline) = upstream { return baseline }
                return .init(commit: nil)
            }
            do throws(Fleet::Fleet.Error) {
                original.spend(with: countings)
                let folder = baselines.isEmpty ? "\(build)/baselines" : baselines
                let kept = "\(folder)/\(original.name)-\(original.commit)-\(try await key(countings, source: source)).json"
                var baseline: Fleet::Fleet.Counted.Baseline
                if let text = Fleet.CI.Command.text(atPath: kept),
                    let found = Fleet::Fleet.Counted.Baseline(kept: text, commit: Git::Git.Object.ID(rawValue: original.commit))
                {
                    baseline = found
                } else {
                    baseline = try await counted(&original)
                    guard baseline.unavailable == nil else { return baseline }
                    try Self.create(folder)
                    try Fleet.Application.Compose.write(baseline.kept + "\n", at: kept)
                }
                try await apart(&countings, scratch: scratch, baseline: &baseline, original: &original, kept: kept)
                return baseline
            } catch {
                return Self.unavailable("the original at \(original.commit) cannot be counted: \(error)", commit: original.commit)
            }
        }

        func counted(_ original: inout Original) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Counted.Baseline {
            let settled = try await settled(&original.countings, source: &original.source, scratch: "\(build)/\(Self.comparisons)")
            guard case .ran = settled else {
                let why = settled.cause.map { ": \($0)" } ?? ""
                return Self.unavailable("the original at \(original.commit) does not build or run here\(why)", commit: original.commit)
            }
            original.isBuilt = true
            var found = Fleet::Fleet.Counted.Baseline(commit: Git::Git.Object.ID(rawValue: original.commit))
            for counting in original.countings {
                let missing = counting.uncounted.map { ($0.declaration, $0.reason) } + counting.absent.sorted().map { ($0, "not on this platform") }
                for (declaration, reason) in missing {
                    for call in Swift.Set(counting.named(declaration) + [counting.written(declaration)]) { found.reasons[call] = reason }
                }
                for result in counting.results {
                    let before = found.counts[result.named]?.count ?? result.count
                    found.counts[result.named] = .init(count: Swift.min(before, result.count), values: result.values)
                    found.reasons[result.named] = nil
                }
            }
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
            for counting in countings { parts += [counting.library.target, counting.types.shared.text, counting.spent.sorted().joined(separator: "\n")] }
            var files = countings.flatMap { $0.written + $0.beside }.sorted()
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
