#if Command
    package import Path
    package import Fleet

    extension Fleet.Conformance {
        package enum Change: Sendable, Hashable {
            case removal(Question)
            case addition(Addition)
        }
    }

    extension Fleet.Conformance.Change {
        package var subject: Fleet.Conformance.Subject {
            switch self {
            case .removal(let question): question.subject
            case .addition(let addition): addition.subject
            }
        }

        package var conformance: Fleet.Conformance.Name {
            switch self {
            case .removal(let question): question.conformance
            case .addition(let addition): addition.conformance
            }
        }

        package var spelled: Swift.String {
            switch self {
            case .removal: "removed"
            case .addition: "added"
            }
        }

        package static func settled<Failure: Swift.Error>(
            _ changes: [Self],
            kept: [Self] = [],
            proof: ([Self]) async throws(Failure) -> Swift.String?
        ) async throws(Failure) -> (kept: [Self], refused: [Self: Swift.String]) {
            guard let last = changes.last else { return ([], [:]) }
            guard let failure = try await proof(kept + changes) else { return (changes, [:]) }
            guard changes.count > 1 else { return ([], [last: failure]) }
            let middle = changes.count / 2
            let first = try await settled(Swift.Array(changes.prefix(middle)), kept: kept, proof: proof)
            let second = try await settled(Swift.Array(changes.dropFirst(middle)), kept: kept + first.kept, proof: proof)
            return (first.kept + second.kept, first.refused.merging(second.refused) { first, _ in first })
        }

        package static func text(_ original: Swift.String, file: Path::Path, applying changes: [Self]) -> Swift.String {
            var keys: Swift.Set<Swift.String> = []
            var additions: [Fleet.Conformance.Addition] = []
            for change in changes {
                switch change {
                case .removal(let question): keys.insert(question.subject.key)
                case .addition(let addition) where addition.subject.file == file: additions.append(addition)
                case .addition: continue
                }
            }
            var text = original
            if !keys.isEmpty { text = Fleet.Conformance.text(removingSendableFrom: text, keys: keys, emptied: true) }
            if !additions.isEmpty { text = Fleet.Conformance.Addition.appended(additions, to: text).text }
            return text
        }
    }
#endif
