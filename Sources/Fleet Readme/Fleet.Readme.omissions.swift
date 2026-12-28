#if Command
    package import Fleet
    package import Fleet_Standard

    extension Fleet.Readme {
        package static func omissions(of standard: Fleet.Standard) -> [Swift.String] {
            standard.omissions.map { omission in
                let named = named(omission.clauses)
                let opening = named.prefix(1).uppercased() + named.dropFirst()
                return switch omission.known {
                case .obsolete: "\(opening): obsolete. \(omission.detail)"
                case .elsewhere: "\(opening): in another package: \(omission.detail)"
                case .advice: "\(opening): advice that code cannot carry out. \(omission.detail)"
                case .later: "\(opening): not done yet, \(omission.issue.map(link) ?? omission.detail)"
                case nil: "\(opening): \(omission.reason)"
                }
            }
        }

        private static func named(_ clauses: [Fleet.Standard.Clause.ID]) -> Swift.String {
            var sections: [Swift.String] = []
            var appendices: [Swift.String] = []
            var rules: [Swift.String] = []
            for clause in clauses {
                switch clause {
                case .section(let number) where number.first?.isLetter == true: appendices.append(number)
                case .section(let number): sections.append(number)
                case .rule(let name): rules.append(code(name))
                }
            }
            return joined(
                [("section", "sections", sections), ("appendix", "appendices", appendices), ("the rule", "the rules", rules)].compactMap { one, more, names in
                    names.isEmpty ? nil : "\(names.count == 1 ? one : more) \(joined(names))"
                }
            )
        }

        private static func joined(_ words: [Swift.String]) -> Swift.String {
            guard let last = words.last, words.count > 1 else { return words.first ?? "" }
            return "\(words.dropLast().joined(separator: ", ")) and \(last)"
        }

        private static func link(_ issue: Swift.String) -> Swift.String {
            let parts = issue.split(separator: "#")
            return parts.count == 2 ? "[\(issue)](https://github.com/\(parts[0])/issues/\(parts[1]))" : issue
        }
    }
#endif
