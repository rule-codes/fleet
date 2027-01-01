#if Command
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        func parted(
            _ countings: inout [Counting],
            source: inout Source,
            scratch: Swift.String,
            upstream: Upstream?
        ) async throws(Fleet::Fleet.Error) -> (parts: [Part], settled: Settled) {
            let chosen = try chosen(among: countings)
            if let failed = try await prepared(&countings, source: &source, scratch: scratch) { return ([], failed) }
            let revision = try await Self.revision(of: source, scratch: scratch)
            let usual = baselines.isEmpty ? "\(build)/\(Self.kept)" : "\(baselines)/\(Self.kept)/\(source.identity)"
            let folder = keep.isEmpty ? usual : keep
            let isKept = revision != nil && revision?.uncommitted != true
            if !isKept { Self.step("no part is kept or taken from an earlier run: this checkout has uncommitted changes, or its commit cannot be read") }
            var content: Swift.String?
            if let revision { content = try await Self.content(of: revision, source: source, scratch: scratch) }
            var keys: [Swift.String] = []
            var done: [Swift.Int: Part] = [:]
            for index in countings.indices {
                let counted = try await key([countings[index]], source: source)
                let key = ([content, upstream?.commit].compactMap { $0 } + [counted]).joined(separator: " ")
                keys.append(key)
                guard countings[index].live else {
                    done[index] = Part(countings[index])
                    continue
                }
                guard isKept, let text = Fleet.CI.Command.text(atPath: Self.file(of: countings[index], in: folder)) else { continue }
                done[index] = Part(kept: text, as: key, of: countings[index])
            }
            var waiting = chosen.filter { done[$0] == nil }
            Self.step("\(done.count) of \(countings.count) targets need no count or were counted at this commit; \(waiting.count) to count now")
            let size = parts > 0 ? Swift.Int(parts) : Swift.max(waiting.count, 1)
            let names = countings.map(\.library.target)
            while !waiting.isEmpty {
                let now = Swift.Set(waiting.prefix(size))
                waiting = Swift.Array(waiting.dropFirst(size))
                let counted = now.sorted().map { names[$0] }.joined(separator: ", ")
                let left = waiting.map { names[$0] }.joined(separator: ", ")
                Self.step(Self.counting + counted + (left.isEmpty ? "" : "; left after them: \(left)"))
                var part = countings.enumerated().map { now.contains($0.offset) ? $0.element : $0.element.waiting }
                let settled = try await settle(&part, source: source, scratch: scratch, keepsPins: true)
                if settled.isRun { try await Self.execute(&part, scratch: scratch, limit: limit) }
                var baseline: Fleet::Fleet.Counted.Baseline?
                if settled.isRun, let upstream {
                    var compared = part.enumerated().filter { now.contains($0.offset) }.map(\.element)
                    baseline = await self.baseline(of: &compared, source: source, scratch: scratch, from: upstream.narrowed(to: compared))
                    var named: [Swift.Int: Counting] = [:]
                    for (index, counting) in zip(now.sorted(), compared) { named[index] = counting }
                    part = part.enumerated().map { named[$0.offset] ?? $0.element }
                }
                var texts: [(text: Swift.String, file: Swift.String)] = []
                for (index, (key, counting)) in zip(keys, part).enumerated() where settled.isRun && now.contains(index) {
                    var counted = Part(counting)
                    counted.baseline = baseline
                    done[index] = counted
                    texts.append((counted.kept(as: key), Self.file(of: counting, in: folder)))
                }
                guard case .ran = settled else { return (done.sorted { $0.key < $1.key }.map(\.value), settled) }
                guard isKept, baseline?.unavailable == nil else { continue }
                try Self.create(folder)
                for (text, file) in texts { try Fleet.Application.Compose.write(text + "\n", at: file) }
            }
            let missing = countings.enumerated().filter { done[$0.offset] == nil }.map(\.element.library.target)
            return (done.sorted { $0.key < $1.key }.map(\.value), missing.isEmpty ? .ran : .part(missing))
        }

        static let kept = "parts"

        static func content(of revision: Revision, source: Source, scratch: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let identity = source.identity.lowercased()
            let folders = try Self.folders(of: "\(scratch)/.build/checkouts")
            let folder = source.built ?? folders.first { Self.basename($0).lowercased() == identity }
            guard let folder else { return revision.commit }
            let tree = try await Fleet.Application.Sweep.Lint.run(["git", "-C", folder, "rev-parse", "\(revision.commit)^{tree}"])
            return tree.code == 0 ? tree.out.filter { !$0.isWhitespace } : revision.commit
        }

        static let counting = "counting "

        static func counting(in said: Swift.String) -> Swift.String? {
            said.split(separator: "\n").last { $0.hasPrefix(Self.said + Self.counting) }.map { Swift.String($0.dropFirst(Self.said.count)) }
        }

        var isParted: Swift.Bool { parts > 0 || !targets.isEmpty }

        func chosen(among countings: [Counting]) throws(Fleet::Fleet.Error) -> [Swift.Int] {
            let names = targets.split(separator: ",").map { Swift.String($0.drop(while: \.isWhitespace)) }
            guard !names.isEmpty else { return Swift.Array(countings.indices) }
            let known = Swift.Set(countings.map(\.library.target))
            let unknown = names.filter { !known.contains($0) }
            guard unknown.isEmpty else {
                throw .configuration("--targets names no counted target: \(unknown.joined(separator: ", ")); the counted targets are \(known.sorted().joined(separator: ", "))")
            }
            return countings.enumerated().filter { names.contains($0.element.library.target) }.map(\.offset)
        }

        static func file(of counting: Counting, in folder: Swift.String) -> Swift.String { "\(folder)/\(counting.library.target).json" }
    }
#endif
