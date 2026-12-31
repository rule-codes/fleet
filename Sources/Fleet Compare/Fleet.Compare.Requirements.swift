#if Command
    package import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Compare {
        package struct Requirements: Sendable {
            var members: [Swift.String: Swift.Set<Swift.String>] = Self.standard
            var inherited: [Swift.String: Swift.Set<Swift.String>] = [:]

            package init() {}
        }
    }

    extension Fleet.Compare.Requirements {
        static let standard: [Swift.String: Swift.Set<Swift.String>] = [
            "AsyncIteratorProtocol": ["next"],
            "AsyncSequence": ["makeAsyncIterator"],
            "CaseIterable": ["allCases"],
            "Codable": ["encode", "init"],
            "Collection": ["startIndex", "endIndex", "index", "count", "isEmpty", "indices"],
            "Comparable": ["<", "<=", ">", ">=", "=="],
            "CustomDebugStringConvertible": ["debugDescription"],
            "CustomStringConvertible": ["description"],
            "Decodable": ["init"],
            "Encodable": ["encode"],
            "Equatable": ["=="],
            "Error": ["localizedDescription"],
            "Hashable": ["==", "hash", "hashValue"],
            "Identifiable": ["id"],
            "IteratorProtocol": ["next"],
            "LosslessStringConvertible": ["init", "description"],
            "RawRepresentable": ["rawValue", "init"],
            "Sequence": ["makeIterator", "underestimatedCount"],
        ]

        package mutating func read(_ text: Swift.String) {
            let visitor = Visitor(viewMode: .sourceAccurate)
            visitor.walk(Parser.parse(source: text))
            members.merge(visitor.members) { $0.union($1) }
            inherited.merge(visitor.inherited) { $0.union($1) }
        }

        package func require(_ declaration: Fleet.Compare.Declaration) -> Swift.Bool {
            guard let owner = declaration.owner.last else { return false }
            var pending = Swift.Array(inherited[owner] ?? [])
            var seen: Swift.Set<Swift.String> = []
            while let next = pending.popLast() {
                guard seen.insert(next).inserted else { continue }
                if members[next]?.contains(declaration.name) == true { return true }
                pending += inherited[next] ?? []
            }
            return false
        }
    }
#endif
