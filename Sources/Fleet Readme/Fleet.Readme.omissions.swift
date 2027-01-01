#if Command
    package import Fleet
    package import Fleet_Standard

    extension Fleet.Readme {
        package static func omissions(of standard: Fleet.Standard) -> [Swift.String] {
            standard.omissions.map { omission in
                let named = joined([named(omission.clauses)].filter { !$0.isEmpty } + omission.words)
                let opening = named.prefix(1).uppercased() + named.dropFirst()
                return switch omission.known {
                case .obsolete: "\(opening): obsolete. \(omission.detail)"
                case .elsewhere: "\(opening): in another package: \(omission.detail)"
                case .advice: "\(opening): advice that code cannot carry out. \(omission.detail)"
                case .later: "\(opening): not done yet, \(omission.issue.map(link) ?? omission.detail)"
                case .purpose where omission.clauses.allSatisfy(\.isChapter): "\(opening): \(omission.detail)"
                case .purpose, nil: "\(opening): \(omission.reason)"
                }
            }
        }

        private static func named(_ clauses: [Fleet.Standard.Clause.ID]) -> Swift.String {
            var sections: [Swift.String] = []
            var appendices: [Swift.String] = []
            var rules: [Swift.String] = []
            var sentences: [Swift.String] = []
            var chapters: [Swift.String] = []
            for clause in clauses {
                switch clause {
                case .section(let number) where number.contains(/^[A-Z](?:\.|$)/): appendices.append(number)
                case .section(let number): sections.append(number.first?.isLetter == true ? code(number) : number)
                case .rule(let name): rules.append(code(name))
                case .sentence(let name): sentences.append(code(name))
                case .chapter(let anchor): chapters.append(code(anchor))
                }
            }
            return joined(
                [
                    ("section", "sections", sections), ("appendix", "appendices", appendices), ("the rule", "the rules", rules),
                    ("the sentence", "the sentences", sentences), ("the chapter", "the chapters", chapters),
                ]
                .compactMap { one, more, names in names.isEmpty ? nil : "\(names.count == 1 ? one : more) \(joined(names))" }
            )
        }

        static func joined(_ words: [Swift.String]) -> Swift.String {
            let opening = words.dropLast().joined(separator: ", ")
            return ((opening.isEmpty ? [] : [opening]) + words.suffix(1)).joined(separator: " and ")
        }

        private static func link(_ issue: Swift.String) -> Swift.String {
            "[\(issue)](https://github.com/\(issue.split(separator: "#").joined(separator: "/issues/")))"
        }
    }
#endif
