internal import JSON

extension Fleet.Inventory {
    public static func computed(_ placement: [Swift.UInt8], by catalogue: [Swift.UInt8]) throws(Fleet.Error) -> Swift.String {
        let document = try parsed(placement, as: "rule.codes' inventory")
        let listed = try parsed(catalogue, as: "census's catalogue")
        guard let entries = listed["entries"].array else {
            throw .configuration("census's catalogue holds no entries array")
        }
        var classes: [Swift.String: Swift.String] = [:]
        var takes: [Swift.String: [JSON]] = [:]
        for entry in entries {
            guard let repository = Swift.String(entry["repository"] as JSON?)?.lowercased() else { continue }
            classes[repository] = Swift.String(entry["computed"] as JSON?)
            takes[repository] = (entry["takes"].array ?? []) + (entry["gated"].array ?? [])
        }
        guard let rows = document["placement"].array, let members = document.object else {
            throw .configuration("rule.codes' inventory holds no placement array")
        }
        let classed = rows.map { row -> JSON in
            guard let fields = row.object, let repository = Swift.String(row["repository"] as JSON?)?.lowercased() else { return row }
            let stated = Swift.String(row["class"] as JSON?)
            let isComputed = stated == nil || Fleet.Kind.computes(stated)
            var kept = fields.map { ($0.key, $0.value) }.filter { !isComputed || $0.0 != "class" }
            if isComputed, let found = classes[repository] { kept.append(("class", .string(found))) }
            if let taken = takes[repository], !taken.isEmpty { kept.append(("takes", .array(taken))) }
            return .object(kept)
        }
        return JSON.object(
            members.map { ($0.key, $0.key == "placement" ? .array(classed) : $0.value) }
        ).serialize()
    }

    private static func parsed(_ bytes: [Swift.UInt8], as subject: Swift.String) throws(Fleet.Error) -> JSON {
        do throws(JSON.Error) {
            return try JSON.parse(Swift.String(decoding: bytes, as: Swift.UTF8.self))
        } catch {
            throw .configuration("\(subject) is not JSON: \(error)")
        }
    }
}
