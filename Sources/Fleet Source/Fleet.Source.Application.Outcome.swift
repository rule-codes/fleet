#if Command
    import Fleet
    import Git
    import Source_Repair

    extension Fleet.Source.Application {
        struct Outcome {
            let operations: [Fleet::Fleet.Source.Repair.Operation]
            let postconditions: [Fleet::Fleet.Source.Repair.Postcondition]
            let rewritten: [Git.Path]
            let added: [Git.Path]
            let deleted: [Git.Path]
            let moved: [(from: Git.Path, to: Git.Path)]
        }
    }

    extension Fleet.Source.Application.Outcome {
        init(from originals: [Git.Path: [Swift.UInt8]], to state: [Git.Path: [Swift.UInt8]]) {
            var operations: [Fleet::Fleet.Source.Repair.Operation] = []
            var postconditions: [Fleet::Fleet.Source.Repair.Postcondition] = []
            var rewritten: [Git.Path] = []
            var deleted: [Git.Path] = []
            var moved: [(from: Git.Path, to: Git.Path)] = []
            let arrived = state.filter { originals[$0.key] == nil }.sorted { $0.key < $1.key }
            var arrivals = Swift.Dictionary(grouping: arrived, by: \.value).mapValues(Swift.ArraySlice.init)
            for (path, original) in originals.sorted(by: { $0.key < $1.key }) {
                let expected = Fleet.Source.Application.digest(original)
                guard let contents = state[path] else {
                    postconditions.append(.absent(path: path.description))
                    if let destination = arrivals[original]?.popFirst()?.key {
                        operations.append(.move(from: path, to: destination, expected: expected))
                        postconditions.append(.file(path: destination.description, digest: expected))
                        moved.append((path, destination))
                    } else {
                        operations.append(.delete(path: path, expected: expected))
                        deleted.append(path)
                    }
                    continue
                }
                guard contents != original else { continue }
                operations.append(.rewrite(path: path, expected: expected, replacement: contents))
                postconditions.append(.file(path: path.description, digest: Fleet.Source.Application.digest(contents)))
                rewritten.append(path)
            }
            let taken = Swift.Set(moved.map(\.to))
            let created = arrived.filter { !taken.contains($0.key) }
            for (path, contents) in created {
                operations.append(.create(path: path, contents: contents))
                postconditions.append(.file(path: path.description, digest: Fleet.Source.Application.digest(contents)))
            }
            self.init(
                operations: operations,
                postconditions: postconditions,
                rewritten: rewritten,
                added: created.map(\.key),
                deleted: deleted,
                moved: moved
            )
        }
    }
#endif
