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
