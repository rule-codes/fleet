#if Command
    internal import Source
    internal import Source_Identity
    package import JSON
    internal import Product_Macro
    package import Fleet

    extension Fleet.Reason.Listing {
        @Memberwise
        package struct Repository {
            package let slug: Fleet.Repository.Slug
            package let isKnown: Swift.Bool
            package let reasons: [Fleet.Reason]
            package var read: Swift.String?
        }
    }

    extension Fleet.Reason.Listing.Repository {
        init(json: JSON) throws(Fleet.Error) {
            guard let slug = Swift.String(json["repository"] as JSON?).flatMap({ Fleet.Repository.Slug($0) }), let isKnown = Swift.Bool(json["known"]),
                let rows = json["reasons"].array
            else { throw .configuration("a repository of the answer needs repository, known and reasons") }
            self.init(slug: slug, isKnown: isKnown, reasons: try Fleet.Reason.list(stated: rows), read: Swift.String(json["read"] as JSON?))
        }

        package var json: JSON {
            .object(
                [("repository", .string(slug.description)), ("known", .bool(isKnown)), ("reasons", .array(reasons.map(\.json)))]
                    + (read.map { [("read", .string($0))] } ?? [])
            )
        }

        package func digest(of claims: Swift.Set<Fleet.Reason.Claim>) -> Swift.String? {
            let read = reasons.filter { claims.contains($0.claim) }
            guard !read.isEmpty else { return nil }
            let code = Fleet.Reason.joined([read]).flatMap { [$0.place.name, $0.place.digest.description, $0.claim.spelled, $0.text] }
            return Source::Source.Identity(["reasons"], code: code).digest.description
        }
    }
#endif
