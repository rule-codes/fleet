#if Command
    import File_System
    import Fleet
    import Fleet_Reason
    internal import Source_Identity
    import Sweep

    extension Fleet.Application.Sweep {
        struct Reasons {
            let file: Swift.String
            private let listing: Fleet::Fleet.Reason.Listing
        }
    }

    extension Fleet.Application.Sweep.Reasons {
        static let name = "reasons.json"

        init?(in work: Swift.String) throws(Fleet::Fleet.Error) {
            let file = "\(work)/\(Self.name)"
            guard File(try Fleet.Application.Compose.path(file)).stat.isFile else { return nil }
            self.init(file: file, listing: try .init(json: try Fleet.Application.Sweep.read(file)))
        }

        static func arguments(_ reasons: Self?, for name: Swift.String, of owner: Swift.String) -> [Swift.String] {
            ["--repository", "\(owner)/\(name)"] + (reasons.map { ["--reasons", $0.file] } ?? [])
        }

        var safe: [Swift.String: Swift.String] {
            listing.repositories.reduce(into: [:]) { digests, repository in
                let safe = repository.reasons.filter { $0.claim == .safe }.map { Sweep::Sweep.Reason(place: $0.place.name, code: $0.place.digest.description) }
                digests[repository.slug.description.lowercased()] = Sweep::Sweep.Reason.digest(of: safe)
            }
        }

        static func safe(in reasons: Self?, of heads: [Swift.String: Fleet.Application.Sweep.Head]) -> [Swift.String: Swift.String] {
            guard let safe = reasons?.safe else { return [:] }
            return heads.reduce(into: [:]) { digests, head in digests[head.key] = safe["\(head.value.owner)/\(head.key)".lowercased()] }
        }

        static func check(_ check: Swift.String, reading claims: Swift.Set<Fleet::Fleet.Reason.Claim>, of slug: Fleet::Fleet.Repository.Slug, in reasons: Self?) -> Swift.String {
            reasons?.listing[slug]?.digest(of: claims).map { "\(check) reasons:\($0)" } ?? check
        }
    }
#endif
