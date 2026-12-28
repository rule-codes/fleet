#if Command
    internal import Fleet

    extension Fleet.Standard.Clause {
        package enum ID: Hashable {
            case section(Swift.String)
            case rule(Swift.String)
        }
    }

    extension Fleet.Standard.Clause.ID: Swift.CustomStringConvertible {
        package init?(_ text: Swift.String) {
            let words = text.split(separator: " ").map(Swift.String.init)
            guard words.count == 2 else { return nil }
            switch words[0] {
            case "section": self = .section(words[1])
            case "rule": self = .rule(words[1])
            default: return nil
            }
        }

        package var description: Swift.String {
            switch self {
            case .section(let number): "section \(number)"
            case .rule(let name): "rule \(name)"
            }
        }
    }
#endif
