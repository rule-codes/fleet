#if Command
    import Git
    import Fleet
    import Fleet_Index
    import Fleet_Laws

    extension Fleet.Required.Package {
        static func exercised(_ requirements: Swift.Set<Swift.String>, in input: Fleet.Required.Input) -> Swift.Set<Swift.String> {
            let supports: [Fleet.Laws.Source] = input.sources.merging(input.tests) { first, _ in first }
                .sorted { $0.key < $1.key }
                .compactMap { file, text in
                    let components = file.split(separator: "/")
                    guard components.count > 2, components[0] == "Sources", components[1].hasSuffix("Test Support"),
                        let path = Git::Git.Path(rawValue: file)
                    else { return nil }
                    return (path, text)
                }
            var parts: [Swift.String: Fleet.Required.Part] = [:]
            var waiting: [Fleet.Required.Part] = []
            let laws = Fleet.Laws(supports: supports).functions
            for (path, text) in supports {
                guard let occurrences = input.records[path.description] else { continue }
                let spans = Dictionary(grouping: Fleet.Required.spans(in: text), by: \.line)
                for law in laws where law.file == path {
                    waiting += (spans[law.line] ?? []).map { .init(file: path, span: $0, occurrences: occurrences) }
                }
                for occurrence in occurrences where occurrence.roles.contains(.definition) && !occurrence.roles.contains(.implicit) {
                    let name = Fleet.Required.base(occurrence.symbol.name)
                    guard let span = spans[occurrence.line]?.first(where: { $0.name == name }) else { continue }
                    parts[occurrence.symbol.identifier] = .init(file: path, span: span, occurrences: occurrences)
                }
            }
            var found: Swift.Set<Swift.String> = []
            var seen: Swift.Set<Swift.String> = []
            while let part = waiting.popLast() {
                for occurrence in part.uses {
                    let identifier = occurrence.symbol.identifier
                    if requirements.contains(identifier) { found.insert(identifier) }
                    if let helper = parts[identifier], seen.insert(identifier).inserted { waiting.append(helper) }
                }
            }
            return found
        }
    }
#endif
