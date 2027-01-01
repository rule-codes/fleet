#if Command
    import File_System
    import Fleet
    import Fleet_Reason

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

        static func check(_ check: Swift.String, reading claims: Swift.Set<Fleet::Fleet.Reason.Claim>, of slug: Fleet::Fleet.Repository.Slug, in reasons: Self?) -> Swift.String {
            reasons?.listing[slug]?.digest(of: claims).map { "\(check) reasons:\($0)" } ?? check
        }
    }
#endif
