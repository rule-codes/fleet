internal import Cardinal
internal import JSON

extension Fleet {
    public struct Inventory: Swift.Sendable, Swift.Hashable {
        private let rows: [Swift.String: Row]

        public init(rows: [Row]) {
            var keyed: [Swift.String: Row] = [:]
            for row in rows { keyed[row.repository.description.lowercased()] = row }
            self.rows = keyed
        }
    }
}

extension Fleet.Inventory {
    public static let location: Swift.String = "https://rule.codes/repositories/placement.json"
    public static let catalogue: Swift.String = "https://rule.codes/packages.json"

    public init(_ bytes: [Swift.UInt8]) throws(Fleet.Error) {
        let document: JSON
        do throws(JSON.Error) {
            document = try JSON.parse(Swift.String(decoding: bytes, as: Swift.UTF8.self))
        } catch {
            throw .configuration("rule.codes' inventory is not JSON: \(error)")
        }
        guard let placement = document["placement"].array ?? document.array else {
            throw .configuration("rule.codes' inventory holds no placement array")
        }
        var rows: [Row] = []
        rows.reserveCapacity(placement.count)
        for (index, row) in placement.enumerated() {
            guard let repository = Swift.String(row["repository"] as JSON?).flatMap({ Fleet.Repository.Slug($0) }) else {
                throw .configuration("row \(index) of rule.codes' inventory names no repository as owner/name")
            }
            let stated = row["statement"].isObject ? row["statement"] : row
            rows.append(
                .init(
                    repository: repository,
                    owner: Swift.String(row["owner"] as JSON?) ?? repository.owner.description,
                    visibility: Swift.String(row["visibility"] as JSON?) ?? "",
                    archived: Swift.Bool(row["archived"]) ?? false,
                    kind: Swift.String(stated["class"] as JSON?) ?? Swift.String(row["computed"] as JSON?),
                    description: Swift.String(row["description"] as JSON?),
                    readme: Swift.String(stated["readme"] as JSON?),
                    platforms: (stated["platforms"].array ?? []).compactMap { Swift.String($0 as JSON?) },
                    embeddedTarget: Swift.String(stated["embedded-target"] as JSON?) ?? Swift.String(stated["embeddedTarget"] as JSON?),
                    upstream: Swift.String(stated["upstream"] as JSON?),
                    matches: Swift.String(stated["matches"] as JSON?),
                    baseline: Swift.String(stated["baseline"] as JSON?),
                    ci: Swift.String(stated["ci"] as JSON?),
                    depth: Swift.Int(row["depth"]).flatMap(Swift.UInt.init(exactly:)).map(Cardinal.init),
                    vendor: Swift.String(stated["vendor"] as JSON?),
                    clash: Swift.String(stated["clash"] as JSON?),
                    later: try Self.later(stated["later"].array ?? [], of: repository),
                    excludes: try Self.excludes(stated["excludes"].array ?? [], of: repository),
                    platform: Swift.Bool(stated["platform"]) ?? false,
                    layer: Swift.String(stated["layer"] as JSON?).flatMap(Fleet.Repository.Layer.init(rawValue:)),
                    takes: Swift.Set((row["takes"].array ?? []).compactMap { Swift.String($0 as JSON?)?.lowercased() })
                )
            )
        }
        self.init(rows: rows)
    }

    private static func later(_ stated: [JSON], of repository: Fleet.Repository.Slug) throws(Fleet.Error) -> [Row.Later] {
        var later: [Row.Later] = []
        for item in stated {
            guard let document = Swift.String(item["document"] as JSON?), let follows = Swift.Bool(item["follows"]),
                let reason = Swift.String(item["reason"] as JSON?)
            else { throw .configuration("\(repository) states a later document in rule.codes' inventory that is no document, follows and reason") }
            later.append(.init(document: document, follows: follows, reason: reason))
        }
        return later
    }

    private static func excludes(_ stated: [JSON], of repository: Fleet.Repository.Slug) throws(Fleet.Error) -> [Row.Exclusion] {
        var excludes: [Row.Exclusion] = []
        for item in stated {
            guard let what = item["what"].array, !what.isEmpty, what.allSatisfy({ $0.isString }), let reason = Swift.String(item["reason"] as JSON?),
                let detail = Swift.String(item["detail"] as JSON?)
            else { throw .configuration("\(repository) states something left out in rule.codes' inventory that is no what, reason and detail") }
            excludes.append(
                .init(
                    what: what.compactMap { Swift.String($0 as JSON?) },
                    reason: reason,
                    detail: detail,
                    kind: Swift.String(item["kind"] as JSON?),
                    platform: Swift.String(item["platform"] as JSON?)
                )
            )
        }
        return excludes
    }

    public subscript(repository: Swift.String) -> Row? {
        rows[repository.lowercased()]
    }

    public func namespaces(of name: Swift.String) -> Swift.Set<Swift.String> {
        guard Fleet.Repository.Name.namespace(name) == nil else { return [] }
        var held: Swift.Set<Swift.String> = []
        var prefix = ""
        for word in name.lowercased().split(separator: "-").dropLast() {
            prefix += prefix.isEmpty ? word : "-" + word
            if !holders(of: prefix).isEmpty || !holders(of: "\(prefix)-publications").isEmpty { held.insert(prefix) }
        }
        return held
    }

    public func neighbours(of name: Swift.String) -> Swift.Set<Swift.String> {
        let own = name.lowercased()
        guard let authority = own.split(separator: "-").first else { return [] }
        return Swift.Set(
            rows.values.map { $0.repository.name.lowercased() }.filter { other in
                other.hasPrefix("\(authority)-") && other != own && !own.hasPrefix("\(other)-") && Fleet.Repository.Name.namespace(other) == nil
            }
        )
    }

    public func foundation(of repository: Fleet.Repository.Slug) -> Swift.Set<Swift.String> {
        var found: Swift.Set<Swift.String> = []
        var pending = [repository.description.lowercased()]
        while let next = pending.popLast() {
            for taken in rows[next]?.takes ?? [] where found.insert(taken).inserted { pending.append(taken) }
        }
        return found
    }

    public var forks: [Row] {
        rows.values.filter { $0.kind == "fork" && !$0.archived }.sorted { $0.repository.description < $1.repository.description }
    }

    public func holders(of name: Swift.String) -> [Fleet.Repository.Slug] {
        let wanted = name.lowercased()
        return rows.values.map({ $0.repository })
            .filter { $0.name.lowercased() == wanted }
            .sorted { $0.description < $1.description }
    }
}
