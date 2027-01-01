#if Command
    package import JSON
    package import Package
    package import Version
    import Product_Macro
    package import Fleet

    extension Fleet.Readme {
        @Memberwise
        package struct Fork: Sendable, Hashable {
            package let repository: Fleet.Repository.Slug
            package let original: Original
            @Default(nil)
            package let version: Version.Semantic?
            package let documents: [Document]
            @Default(nil)
            package let product: Package.Product.Name?
            @Default([])
            package let differences: [Swift.String]
        }
    }

    extension Fleet.Readme.Fork {
        package static let unnamed: Swift.String =
            "rule.codes' inventory names no original of this repository, so there is no README of a fork to generate"

        package static func empty(_ repository: Fleet.Repository.Slug) -> JSON {
            let none = ["README-GENERATED", "README-INTERFACE-STALE", "README-NOTICE", "README-START", "README-LEFT-OUT", "README-HANDWRITTEN", "README-INDEPENDENCE"]
            return .object([("package", .string(repository.description)), ("state", .string("empty")), ("ground", .string(unnamed))] + none.map { ($0, .number(0)) })
        }

        package var isFinished: Swift.Bool { documents.contains(where: \.isOurs) }

        var theirs: [Document] { documents.filter { !$0.isOurs }.sorted { $0.name < $1.name } }

        var licences: [Swift.String] {
            if let licence = original.licence { return [licence] }
            return theirs.reduce(into: []) { named, document in
                named += document.licences.filter { !named.contains($0) }
            }
        }

        var notices: [Document] {
            let named = Swift.Set(licences)
            let kept = theirs.filter { $0.licences.isEmpty || !named.isDisjoint(with: $0.licences) }
            return kept.contains { !$0.licences.isEmpty } ? kept : theirs
        }

        var parts: [Document] {
            let notices = Swift.Set(notices)
            return theirs.filter { !notices.contains($0) }
        }
    }
#endif
