#if Command
    internal import Source
    internal import Source_Identity
    package import JSON
    package import Fleet

    extension Fleet.Reason {
        package static func list(parsing text: Swift.String) throws(Fleet.Error) -> [Self] {
            guard let entries = try json(parsing: text).array else { throw .configuration("the reasons are no JSON array") }
            return try list(entries)
        }

        package static func json(parsing text: Swift.String) throws(Fleet.Error) -> JSON {
            do throws(JSON.Error) {
                return try JSON.parse(text)
            } catch {
                throw .configuration("the reasons are no JSON: \(error)")
            }
        }

        package static func list(_ entries: [JSON]) throws(Fleet.Error) -> [Self] {
            var reasons: [Self] = []
            for entry in entries { reasons.append(try Self(json: entry)) }
            return reasons
        }

        static func list(stated entries: [JSON]) throws(Fleet.Error) -> [Self] {
            try list(entries.filter { entry in Swift.String(entry["claim"] as JSON?).map { Claim(rawValue: $0) != nil } ?? true })
        }

        package static func joined(_ lists: [[Self]]) -> [Self] {
            var seen: Swift.Set<Source::Source.Identity> = []
            return lists.joined().filter { seen.insert($0.place).inserted }
                .sorted { ($0.place.name, $0.place.digest.description) < ($1.place.name, $1.place.digest.description) }
        }

        init(json entry: JSON) throws(Fleet.Error) {
            guard let name = Swift.String(entry["place"] as JSON?), let digest = Swift.String(entry["digest"] as JSON?),
                let claim = Swift.String(entry["claim"] as JSON?).flatMap(Claim.init(rawValue:)),
                let text = Swift.String(entry["reason"] as JSON?) ?? Swift.String(entry["text"] as JSON?), text.contains(where: { !$0.isWhitespace }),
                let writer = Self.job(entry["job"]) ?? Self.job(entry["writer"]) ?? Self.job(entry["writer"]["job"])
            else { throw .configuration("a reason needs place, digest, claim, reason and the number of its job, as job or writer: \(entry.serialize())") }
            self.init(place: .init(name: name, digest: .init(digest)), claim: claim, text: text, writer: writer)
        }

        var json: JSON {
            .object([
                ("place", .string(place.name)), ("digest", .string(place.digest.description)), ("claim", .string(claim.spelled)), ("reason", .string(text)),
                ("job", .number(writer.number)),
            ])
        }

        private static func job(_ value: JSON) -> Job? {
            value.isNumber ? Swift.Int(value.serialize()).flatMap(Job.init) : nil
        }
    }
#endif
