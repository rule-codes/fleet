#if Command
    package import JSON
    package import Fleet

    extension Fleet.Reason {
        package struct Listing {
            private var held: [Swift.String: Repository] = [:]

            package init() {}
        }
    }

    extension Fleet.Reason.Listing {
        package init(json: JSON) throws(Fleet.Error) {
            guard let rows = json["repositories"].array else { throw .configuration("the answer names no repositories") }
            self.init()
            for row in rows { insert(try Repository(json: row)) }
        }

        package var json: JSON {
            .object([("repositories", .array(repositories.map(\.json)))])
        }

        package var repositories: [Repository] { held.sorted { $0.key < $1.key }.map(\.value) }

        package subscript(_ slug: Fleet.Repository.Slug) -> Repository? { held[Self.key(slug)] }

        package mutating func insert(_ repository: Repository) { held[Self.key(repository.slug)] = repository }

        package func lacking(_ asked: [Fleet.Repository.Slug]) -> [Fleet.Repository.Slug] { asked.filter { self[$0] == nil } }

        private static func key(_ slug: Fleet.Repository.Slug) -> Swift.String { slug.description.lowercased() }
    }
#endif
