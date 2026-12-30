#if Command
    import Fleet
    import JSON

    extension Fleet.Application.Release.Evidence.Copies {
        struct Index: Swift.Sendable {
            let sources: [Source]
            let places: [Swift.String: (source: Swift.Int, file: Swift.Int, at: Swift.Int)]
        }
    }

    extension Fleet.Application.Release.Evidence.Copies.Index {
        init(_ sources: [Fleet.Application.Release.Evidence.Copies.Source]) {
            var places: [Swift.String: (source: Swift.Int, file: Swift.Int, at: Swift.Int)] = [:]
            for (source, held) in sources.enumerated() {
                for (file, entry) in held.files.enumerated() {
                    for (at, key) in Self.windows(entry.lines).enumerated() where places[key] == nil {
                        places[key] = (source, file, at)
                    }
                }
            }
            self.init(sources: sources, places: places)
        }

        static func windows(_ lines: [Fleet.Application.Release.Evidence.Copies.Line]) -> [Swift.String] {
            let size = Fleet.Application.Release.Evidence.Copies.window
            guard lines.count >= size else { return [] }
            return (0...(lines.count - size)).map { start in lines[start..<(start + size)].map(\.text).joined(separator: "\n") }
        }

        func matches(_ file: Swift.String, _ lines: [Fleet.Application.Release.Evidence.Copies.Line]) -> [Fleet.Application.Release.Evidence.Copies.Match] {
            var found: [Fleet.Application.Release.Evidence.Copies.Match] = []
            var last: (source: Swift.Int, file: Swift.Int, at: Swift.Int, start: Swift.Int)?
            for (at, key) in Self.windows(lines).enumerated() {
                guard let place = places[key] else { continue }
                if let held = last, held.source == place.source, held.file == place.file, at - held.start == place.at - held.at {
                    let size = at - held.start + Fleet.Application.Release.Evidence.Copies.window
                    if let end = found.indices.last, size <= found[end].count + Fleet.Application.Release.Evidence.Copies.window {
                        found[end].count = size
                        continue
                    }
                }
                let source = sources[place.source]
                found.append(
                    .init(
                        file: file,
                        line: lines[at].number,
                        count: Fleet.Application.Release.Evidence.Copies.window,
                        source: source.name,
                        sourceFile: source.files[place.file].path,
                        sourceLine: source.files[place.file].lines[place.at].number
                    )
                )
                last = (place.source, place.file, place.at, at)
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
                    ("files", .number(source.files.count)), ("lines", .number(source.files.reduce(0) { $0 + $1.lines.count })),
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
