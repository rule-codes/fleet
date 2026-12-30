#if Command
    import Fleet
    import JSON

    extension Fleet.Application.Release.Evidence.Copies {
        struct Index: Swift.Sendable {
            let sources: [Source]
            let places: [Swift.String: Place]
        }
    }

    extension Fleet.Application.Release.Evidence.Copies.Index {
        struct Place: Swift.Sendable {
            let source: (index: Swift.Int, name: Swift.String)
            let file: (index: Swift.Int, path: Swift.String)
            let at: Swift.Int
            let line: Swift.Int
        }
    }

    extension Fleet.Application.Release.Evidence.Copies.Index {
        init(_ sources: [Fleet.Application.Release.Evidence.Copies.Source]) {
            var places: [Swift.String: Place] = [:]
            for (source, held) in sources.enumerated() {
                for (file, entry) in held.files.enumerated() {
                    for (at, (line, key)) in zip(entry.lines, Self.windows(entry.lines)).enumerated() where places[key] == nil {
                        places[key] = .init(source: (source, held.name), file: (file, entry.path), at: at, line: line.number)
                    }
                }
            }
            self.init(sources: sources, places: places)
        }

        static func windows(_ lines: [Fleet.Application.Release.Evidence.Copies.Line]) -> [Swift.String] {
            let size = Fleet.Application.Release.Evidence.Copies.window
            guard lines.count >= size else { return [] }
            return (0...(lines.count - size)).map { start in lines.dropFirst(start).prefix(size).map(\.text).joined(separator: "\n") }
        }

        func matches(_ file: Swift.String, _ lines: [Fleet.Application.Release.Evidence.Copies.Line]) -> [Fleet.Application.Release.Evidence.Copies.Match] {
            var found: [Fleet.Application.Release.Evidence.Copies.Match] = []
            var last: (place: Place, start: Swift.Int, reach: Swift.Int)?
            for (at, (line, key)) in zip(lines, Self.windows(lines)).enumerated() {
                guard let place = places[key] else { continue }
                if let held = last, held.place.source.index == place.source.index, held.place.file.index == place.file.index {
                    let reach = at &- held.start
                    if reach == place.at &- held.place.at, reach <= held.reach &+ Fleet.Application.Release.Evidence.Copies.window, !found.isEmpty {
                        found[found.count - 1].count = reach &+ Fleet.Application.Release.Evidence.Copies.window
                        last = (held.place, held.start, reach)
                        continue
                    }
                }
                found.append(
                    .init(
                        file: file,
                        line: line.number,
                        count: Fleet.Application.Release.Evidence.Copies.window,
                        source: place.source.name,
                        sourceFile: place.file.path,
                        sourceLine: place.line
                    )
                )
                last = (place, at, 0)
            }
            return found
        }

        func text(of part: Fleet.Application.Release.Evidence.Part) throws(Fleet::Fleet.Error) -> Swift.String {
            let own = try Fleet.Application.Release.Evidence.Copies.Source(name: part.name, version: part.version, sha: part.sha, under: part.checkout)
            let found = own.files.flatMap { matches($0.path, $0.lines) }
            let size = Fleet.Application.Release.Evidence.Copies.window
            let compared = sources.map { source -> JSON in
                .object([
                    ("name", .string(source.name)), ("version", .string(source.version)), ("commit", .string(source.sha)),
                    ("files", .number(source.files.count)), ("lines", .number(source.files.map(\.lines).joined().count)),
                ])
            }
            let limits = [
                "code taken from any source not listed under compared, which is most code that exists",
                "code whose names, order or line breaks were changed, or that was translated from another language",
                "a copy shorter than \(size) lines, comments not counted",
                "what an AI tool wrote from memory of a source that is not listed",
            ]
            let tool = Fleet.Application.Version.built.isEmpty ? "built without a commit" : Fleet.Application.Version.built
            let document = JSON.object([
                ("package", .string(part.name)),
                ("version", .string(part.version)),
                ("commit", .string(part.sha)),
                ("tool", .object([("name", .string("rule codes release plan")), ("commit", .string(tool))])),
                (
                    "method",
                    .string(
                        "\(size) lines in a row that are the same, after blank lines, comments, imports and lines without a letter or a digit were left out and spaces made one"
                    )
                ),
                ("files", .number(own.files.count)),
                ("compared", .array(compared)),
                ("matches", .array(found.map(\.json))),
                ("cannot find", .array(limits.map { .string($0) })),
            ])
            return document.serialize() + "\n"
        }
    }
#endif
