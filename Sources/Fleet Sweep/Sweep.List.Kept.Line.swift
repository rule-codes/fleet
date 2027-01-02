#if Command
    package import Git
    package import JSON
    package import Fleet
    package import Sweep

    extension Sweep::Sweep.List.Kept {
        package struct Line: Swift.Sendable {
            package let key: Swift.String
            package let repository: Fleet.Repository.Slug
            package var origin: Sweep::Sweep.Result.Origin
            package let line: JSON

            package init(key: Swift.String, repository: Fleet.Repository.Slug, origin: Sweep::Sweep.Result.Origin = .init(run: "", at: ""), line: JSON) {
                self.key = key
                self.repository = repository
                self.origin = origin
                self.line = line.object.map { .object($0.filter { $0.key != Self.sites }.map { ($0.key, $0.value) }) } ?? line
            }
        }
    }

    extension Sweep::Sweep.List.Kept.Line {
        static let sites = "sites"
    }

    extension Sweep::Sweep.List.Kept.Line {
        package init(json: JSON) throws(JSON.Error) {
            guard let repository = Fleet.Repository.Slug(Swift.String(json["repository"])) else { throw .missingKey("repository") }
            self.init(
                key: Swift.String(json["key"]),
                repository: repository,
                origin: try .init(json: json["origin"]),
                line: json["line"]
            )
        }

        package var json: JSON {
            get throws(JSON.Error) {
                .object([("key", .string(key)), ("repository", .string(repository.description)), ("origin", try origin.json), ("line", line)])
            }
        }

        package func reused(at commit: Git.Object.ID, count: Swift.String? = nil) -> JSON {
            let note = " (reused from \(origin.run) of \(origin.at): nothing it was measured on has changed)"
            return .object(
                (line.object ?? []).map { key, value -> (Swift.String, JSON) in
                    switch key {
                    case "sha": (key, .string(commit.description))
                    case "detail": (key, .string(Swift.String(value) + note))
                    case "key": (key, .string(count ?? Swift.String(value)))
                    default: (key, value)
                    }
                }
            )
        }
    }
#endif
