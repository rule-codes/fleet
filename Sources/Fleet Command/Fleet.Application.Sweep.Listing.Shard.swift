#if Command
    import File_System
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Listing {
        struct Shard: Swift.Sendable {
            let listing: Fleet.Application.Sweep.Listing
            let id: Swift.String
            let measuring: Fleet.Application.Sweep.Measuring
            let kept: [Swift.String: Fleet::Fleet.Sweep.List.Kept]
        }
    }

    extension Fleet.Application.Sweep.Listing.Shard {
        static let prefix = "keyed-"

        static let separator = "--"

        init?(
            in work: Swift.String,
            id: Swift.String,
            measuring: Fleet.Application.Sweep.Measuring,
            kinds: [Swift.String]
        ) throws(Fleet::Fleet.Error) {
            guard let listing = try Fleet.Application.Sweep.Listing(in: work) else { return nil }
            try self.init(of: listing, id: id, measuring: measuring, kinds: kinds)
        }

        init(
            of listing: Fleet.Application.Sweep.Listing,
            id: Swift.String,
            measuring: Fleet.Application.Sweep.Measuring,
            kinds: [Swift.String]
        ) throws(Fleet::Fleet.Error) {
            var kept: [Swift.String: Fleet::Fleet.Sweep.List.Kept] = [:]
            for kind in kinds { kept[kind] = try listing.kept(kind) }
            self.init(listing: listing, id: id, measuring: measuring, kept: kept)
        }

        static func kind(of file: Swift.String) -> Swift.String? {
            guard file.hasPrefix(prefix), file.hasSuffix(".jsonl"), let end = file.firstRange(of: separator) else { return nil }
            return Swift.String(file[..<end.lowerBound].dropFirst(prefix.count))
        }

        func key(of name: Swift.String, check: Swift.String) -> Swift.String? {
            Fleet::Fleet.Sweep.Subject(name, in: measuring.graph).map {
                listing.list.key(of: $0, compiler: measuring.compiler, machine: measuring.machine, check: check)
            }
        }

        func line(_ kind: Swift.String, of name: Swift.String, owner: Swift.String, check: Swift.String) -> Fleet::Fleet.Sweep.List.Kept.Line? {
            key(of: name, check: check).flatMap { kept[kind]?.line($0, of: .init(owner: owner, name: name)) }
        }

        func lines(
            of name: Swift.String,
            owner: Swift.String,
            checks: [(kind: Swift.String, check: Swift.String)]
        ) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Sweep.List.Kept.Line]? {
            let lines = checks.compactMap { line($0.kind, of: name, owner: owner, check: $0.check) }
            guard lines.count == checks.count else { return nil }
            for (each, line) in zip(checks, lines) { try write(line, as: each.kind) }
            return lines
        }

        func keep(
            _ line: JSON,
            as kind: Swift.String,
            of name: Swift.String,
            owner: Swift.String,
            check: Swift.String
        ) throws(Fleet::Fleet.Error) {
            let held = listing.list.held(line)
            guard ["green", "red", "excepted", "offplatform", "empty"].contains(Swift.String(held["state"])) || Swift.Bool(held["measured"]) == true,
                let key = key(of: name, check: check)
            else { return }
            try write(.init(key: key, repository: .init(owner: owner, name: name), line: line), as: kind)
        }

        func write(_ line: Fleet::Fleet.Sweep.List.Kept.Line, as kind: Swift.String) throws(Fleet::Fleet.Error) {
            let file = "\(listing.work)/\(Self.prefix)\(kind)\(Self.separator)\(id).jsonl"
            let path = try Fleet.Application.Compose.path(file)
            let earlier = File.System.Stat.exists(at: path) ? try Fleet::Fleet.Composition.text(at: path) : ""
            let text: Swift.String
            do throws(JSON.Error) { text = try line.json.serialize() } catch {
                throw .configuration("a kept result of \(line.repository) is not written as JSON: \(error)")
            }
            try Fleet.Application.Compose.write(earlier + text + "\n", at: file)
        }
    }

    extension Fleet.Application.Sweep.Listing.Shard {
        func result(of name: Swift.String, owner: Swift.String, platform: Swift.String, check: Swift.String) throws(Fleet::Fleet.Error) -> Sweep::Sweep.Result? {
            guard let line = line(platform, of: name, owner: owner, check: check) else { return nil }
            var result: Sweep::Sweep.Result
            do throws(JSON.Error) { result = try .init(json: line.line) } catch { throw .configuration("a kept result of \(name) cannot be read: \(error)") }
            result.origin = line.origin
            return result
        }

        func keep(_ result: Sweep::Sweep.Result, platform: Swift.String, check: Swift.String) throws(Fleet::Fleet.Error) {
            let written = try result.written()
            guard Fleet::Fleet.Sweep.Stored.decides(result), result.origin != nil || Swift.String(listing.list.held(written)["state"]) != "notrun",
                let key = key(of: result.name, check: check)
            else { return }
            var line = result
            line.origin = nil
            let kept = Fleet::Fleet.Sweep.List.Kept.Line(
                key: key,
                repository: .init(owner: result.owner, name: result.name),
                origin: result.origin ?? .init(run: "", at: ""),
                line: try line.written()
            )
            try write(kept, as: platform)
        }
    }
#endif
