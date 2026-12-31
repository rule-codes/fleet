#if Command
    import Git
    import Fleet
    import Compiler
    import Compiler_Symbol_Graph
    import Compiler_Symbol_Index
    import Text

    extension Fleet.Required {
        static func tests(in input: Input, laws: Laws) -> [Test] {
            var spans: [Swift.String: [Span]] = [:]
            for (file, text) in input.tests { spans[file] = Self.spans(in: text) }
            for (file, text) in input.sources where input.records[file]?.contains(where: { laws.suites[$0.symbol.identifier] != nil }) == true {
                spans[file] = Self.spans(in: text)
            }
            var own: Swift.Set<Swift.String> = []
            for file in input.tests.keys {
                for occurrence in input.records[file] ?? []
                where occurrence.roles.contains(.definition) && laws.suites[occurrence.symbol.identifier] == nil {
                    own.insert(occurrence.symbol.identifier)
                }
            }
            var parts: [Swift.String: Part] = [:]
            for (file, spans) in spans {
                guard let path = Git::Git.Path(rawValue: file), let occurrences = input.records[file] else { continue }
                let byLine = Dictionary(grouping: spans, by: \.line)
                for occurrence in occurrences where occurrence.roles.contains(.definition) && !occurrence.roles.contains(.implicit) {
                    let name = base(occurrence.symbol.name)
                    guard let span = byLine[Swift.Int(clamping: occurrence.line.underlying)]?.first(where: { $0.name == name }), span.role == .helper else { continue }
                    let identifier = occurrence.symbol.identifier
                    guard input.tests[file] != nil || laws.suites[identifier] != nil else { continue }
                    parts[identifier] = Part(file: path, span: span, occurrences: occurrences)
                }
            }

            var tests: [Test] = []
            for (file, spans) in spans.sorted(by: { $0.key < $1.key }) where input.tests[file] != nil {
                guard let path = Git::Git.Path(rawValue: file), let occurrences = input.records[file] else { continue }
                for span in spans where span.role == .test {
                    var used: Swift.Set<Swift.String> = []
                    var written: Swift.Set<Swift.String> = []
                    var words: Swift.Set<Swift.String> = []
                    var expects = span.expects
                    var refuses = span.refuses
                    var compares = span.compares
                    var waiting = [Part(file: path, span: span, occurrences: occurrences)]
                    var seen: Swift.Set<Swift.String> = []
                    while let part = waiting.popLast() {
                        for occurrence in part.uses {
                            let identifier = occurrence.symbol.identifier
                            if !own.contains(identifier) { used.insert(identifier) }
                            words.insert(base(occurrence.symbol.name))
                            if occurrence.roles.contains(.write) { written.insert(identifier) }
                            guard let helper = parts[identifier], seen.insert(identifier).inserted else { continue }
                            expects = expects || helper.span.expects
                            refuses = refuses || helper.span.refuses
                            compares = compares || helper.span.compares
                            waiting.append(helper)
                        }
                    }
                    tests.append(
                        .init(
                            name: span.name,
                            file: path,
                            line: span.line,
                            uses: used,
                            writes: written,
                            words: words,
                            expects: expects,
                            refuses: refuses,
                            compares: compares,
                            body: span.body
                        )
                    )
                }
            }
            return tests
        }
    }
#endif
