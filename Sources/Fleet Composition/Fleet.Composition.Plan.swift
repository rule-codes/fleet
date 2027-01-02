#if Command
    internal import Git
    package import JSON
    import Product_Macro
    package import Fleet

    extension Fleet.Composition {
        @Memberwise
        package struct Plan: Swift.Sendable, Swift.Equatable {
            package let parts: [Part]

            package init(
                nodes: [Node],
                budget: Swift.Int,
                most: Swift.Int = .max,
                tested: Swift.Set<Swift.String>? = nil,
                heavy: Swift.Set<Swift.String> = [],
                late: Swift.Set<Swift.String> = [],
                prefix: Swift.String
            ) {
                let ordered = nodes.sorted { $0.name < $1.name }
                let division = Division(nodes: .init(ordered.map { ($0.name, $0) }, uniquingKeysWith: { _, later in later }))
                let candidates = ordered.map { Candidate(node: $0, closure: division.closure(of: $0.name)) }
                func alone(_ candidate: Candidate) -> Swift.Bool {
                    heavy.contains(candidate.name) || late.contains(candidate.name) && division.weight(of: candidate.closure) > budget
                }
                var parts: [Part] = []
                let grouped = Dictionary(grouping: candidates.filter { tested?.contains($0.name) ?? true }) { candidate in
                    division.outside(candidate.closure).isEmpty ? Self.group(of: candidate.node.kind) : 3
                }
                for (group, held) in grouped.sorted(by: { $0.key < $1.key }) {
                    var rest = held
                    while let seed = rest.max(by: { division.weight(of: $0.closure) < division.weight(of: $1.closure) }) {
                        rest.removeAll { $0.name == seed.name }
                        var chosen = [seed.name]
                        var set = seed.closure
                        var total = division.weight(of: set)
                        let cap = Swift.max(budget, total)
                        let limit = alone(seed) ? 1 : total > budget ? Swift.min(most, Self.oversized) : most
                        while chosen.count < limit {
                            let fitting = rest.filter { !alone($0) && (group != 3 || !division.clash($0.closure, set)) }
                                .map { (candidate: $0, cost: division.weight(of: $0.closure.subtracting(set))) }
                            guard let next = fitting.min(by: { $0.cost < $1.cost }) else { break }
                            let sum = Division.sum(total, next.cost)
                            guard sum <= cap else { break }
                            rest.removeAll { $0.name == next.candidate.name }
                            chosen.append(next.candidate.name)
                            set.formUnion(next.candidate.closure)
                            total = sum
                        }
                        parts.append(
                            .init(id: "\(prefix)-\(parts.count + 1)", tested: chosen.sorted(), members: set.sorted(), files: total)
                        )
                    }
                }
                self.parts = parts
            }
        }
    }

    extension Fleet.Composition.Plan {
        package static var oversized: Swift.Int { 10 }
    }

    extension Fleet.Composition.Plan {
        package var json: JSON {
            .object([("parts", .array(parts.map(\.json)))])
        }

        package init(json: JSON) {
            self.init(parts: (json["parts"].array ?? []).map(Part.init(json:)))
        }
    }

    extension Fleet.Composition.Plan.Node {
        package func runs(on platform: Swift.String) -> Swift.Bool {
            platforms.isEmpty || platforms.contains(platform)
        }

        package var json: JSON {
            var members: [(Swift.String, JSON)] = [
                ("name", .string(name)),
                ("sha", .string(sha?.description ?? "")),
                ("class", .string(kind?.name ?? "")),
                ("platforms", .string(platforms.joined(separator: ","))),
                ("target", .string(target)),
                ("files", .number(files)),
                ("deps", .array(dependencies.map(JSON.string))),
                ("content", .string(content)),
                ("nested", .array(nested.map(JSON.string))),
                ("outside", .array(outside.map(JSON.string))),
            ]
            if !differences.isEmpty { members.append(("differences", .array(differences.map(JSON.string)))) }
            if let baseline { members.append(("baseline", .string(baseline.description))) }
            return .object(members)
        }

        package init(json: JSON) {
            self.init(
                name: Swift.String(json["name"]),
                kind: Fleet.Kind(name: Swift.String(json["class"])),
                files: Swift.Int(json["files"]) ?? 0,
                dependencies: (json["deps"].array ?? []).map { Swift.String($0) },
                sha: Git::Git.Object.ID(rawValue: Swift.String(json["sha"])),
                platforms: Self.platforms(Swift.String(json["platforms"])),
                target: Swift.String(json["target"]),
                content: Swift.String(json["content"]),
                nested: (json["nested"].array ?? []).map { Swift.String($0) },
                outside: (json["outside"].array ?? []).map { Swift.String($0) },
                differences: (json["differences"].array ?? []).map { Swift.String($0) },
                baseline: Git::Git.Object.ID(rawValue: Swift.String(json["baseline"]))
            )
        }

        package static func platforms(_ value: Swift.String) -> [Swift.String] {
            value.split(separator: ",").map { name in
                Swift.String(name.filter { $0 != " " && $0 != "\"" && $0 != "'" })
            }.filter { !$0.isEmpty }
        }
    }

    extension Fleet.Composition.Plan.Part {
        package static func first(_ owed: Swift.Set<Swift.String>, in parts: [Self]) -> [Self] {
            guard !owed.isEmpty else { return parts }
            let ordered = parts.map { part in
                var part = part
                part.tested = part.tested.filter(owed.contains) + part.tested.filter { !owed.contains($0) }
                return (part: part, owed: part.tested.count(where: owed.contains))
            }
            return ordered.enumerated()
                .sorted { $0.element.owed != $1.element.owed ? $0.element.owed > $1.element.owed : $0.offset < $1.offset }
                .map(\.element.part)
        }
    }

    extension Fleet.Composition.Plan.Part {
        package var json: JSON {
            .object([
                ("id", .string(id)),
                ("tested", .array(tested.map(JSON.string))),
                ("members", .array(members.map(JSON.string))),
                ("files", .number(files)),
            ])
        }

        package init(json: JSON) {
            self.init(
                id: Swift.String(json["id"]),
                tested: (json["tested"].array ?? []).map { Swift.String($0) },
                members: (json["members"].array ?? []).map { Swift.String($0) },
                files: Swift.Int(json["files"]) ?? 0
            )
        }
    }

    extension Fleet.Composition.Plan {
        static func group(of kind: Fleet.Kind?) -> Swift.Int {
            switch kind {
            case .atom, .extensions: 0
            case .standard: 1
            case .composition, .control, nil: 2
            }
        }
    }
#endif
