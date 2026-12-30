#if Command
    internal import JSON
    internal import Product_Macro
    package import Fleet

    extension Fleet {
        @Memberwise
        package struct Standard: Hashable {
            package let document: Swift.String
            @Default([])
            package let list: [Clause]
            @Default([])
            package let shown: [Shown]
            @Default([])
            package let omissions: [Omission]
        }
    }

    extension Fleet.Standard {
        package static let file = "Tests/Fixtures/Standard.json"

        package var number: Swift.Int? {
            document.hasPrefix("RFC ") ? Swift.Int(document.dropFirst(4)) : nil
        }

        package var asksSentences: Swift.Bool {
            (shown.flatMap(\.clauses) + omissions.flatMap(\.clauses)).contains { id in
                if case .sentence = id { true } else { false }
            }
        }

        package func clauses(in text: Swift.String?) -> [Clause] {
            guard let text else { return list }
            let document = Text(text)
            let read = document.clauses
            guard !read.isEmpty else { return list }
            return asksSentences ? read + document.sentences : read
        }
    }

    extension Fleet.Standard {
        package init(parsing text: Swift.String) throws(Fleet.Error) {
            let read: JSON
            do throws(JSON.Error) {
                read = try JSON.parse(text)
            } catch {
                throw .configuration("\(Self.file) is no JSON: \(error)")
            }
            guard let document = Swift.String(read["document"] as JSON?) else {
                throw .configuration("\(Self.file) names no document, such as \"RFC 4180\"")
            }
            if let key = read.object?.first(where: { !["document", "list", "shown", "left out"].contains($0.key) })?.key {
                throw .configuration("\(Self.file) has a key that is not read: \(key)")
            }
            var list: [Clause] = []
            for entry in read["list"].array ?? [] {
                list.append(.init(id: try Self.id(entry["clause"]), title: Self.text(entry["says"])))
            }
            var shown: [Shown] = []
            for entry in read["shown"].array ?? [] {
                shown.append(.init(clauses: try Self.ids(entry), code: Self.texts(entry["code"]), tests: Self.texts(entry["tests"])))
            }
            var omissions: [Omission] = []
            for entry in read["left out"].array ?? [] {
                let reason = Self.text(entry["reason"])
                let detail = Reason(rawValue: reason).map { Self.text(entry[$0.asks]) } ?? ""
                omissions.append(.init(clauses: try Self.ids(entry), reason: reason, detail: detail))
            }
            self.init(document: document, list: list, shown: shown, omissions: omissions)
        }

        private static func text(_ value: JSON) -> Swift.String { Swift.String(value as JSON?) ?? "" }

        private static func texts(_ value: JSON) -> [Swift.String] { (value.array ?? []).map { text($0) } }

        private static func id(_ value: JSON) throws(Fleet.Error) -> Clause.ID {
            guard let id = Clause.ID(text(value)) else {
                throw .configuration("\(file) names a clause as \"section 2.1\" or \"rule field\", not as \(value.serialize())")
            }
            return id
        }

        private static func ids(_ entry: JSON) throws(Fleet.Error) -> [Clause.ID] {
            var ids: [Clause.ID] = []
            for value in entry["clauses"].array ?? [] { ids.append(try id(value)) }
            guard !ids.isEmpty else { throw .configuration("\(file) has an entry without clauses: \(entry.serialize())") }
            return ids
        }
    }
#endif
