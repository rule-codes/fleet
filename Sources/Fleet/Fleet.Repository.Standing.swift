import Product_Macro

extension Fleet.Repository {
    @Memberwise
    public struct Standing: Swift.Sendable, Swift.Hashable {
        @Default("")
        public let kind: Swift.String
        @Default(true)
        public let published: Swift.Bool
        @Default(nil)
        public let defaults: Swift.Set<Swift.String>?
        @Default(false)
        public let platform: Swift.Bool
        @Default(nil)
        public let layer: Fleet.Repository.Layer?
        @Default(nil)
        public let namespaces: Swift.Set<Swift.String>?
        @Default([])
        public let neighbours: Swift.Set<Swift.String>
        @Default(nil)
        public let title: Swift.String?
        @Default(nil)
        public let publication: [Swift.String]?
        @Default(nil)
        public let upstream: Upstream?
        @Default(nil)
        public let original: Fleet.Repository.Slug?
        @Default(nil)
        public let embedded: Fleet.Repository.Embedded?
        @Default([])
        public let beneath: Swift.Set<Swift.String>
        @Default(false)
        public let swept: Swift.Bool
    }
}

extension Fleet.Repository.Standing {
    internal static let kindVariable: Swift.String = "RULE_STANDING_CLASS"
    internal static let visibilityVariable: Swift.String = "RULE_VISIBILITY"
    internal static let defaultsVariable: Swift.String = "RULE_UPSTREAM_DEFAULT_TRAITS"
    internal static let platformVariable: Swift.String = "RULE_PLATFORM"
    internal static let layerVariable: Swift.String = "RULE_LAYER"
    internal static let namespacesVariable: Swift.String = "RULE_NAMESPACES"
    internal static let neighboursVariable: Swift.String = "RULE_NEIGHBOURS"
    internal static let titleVariable: Swift.String = "RULE_TITLE"
    internal static let publicationVariable: Swift.String = "RULE_PUBLICATION"
    internal static let originalVariable: Swift.String = "RULE_ORIGINAL"
    internal static let embeddedVariable: Swift.String = "RULE_EMBEDDED"
    internal static let beneathVariable: Swift.String = "RULE_BENEATH"
    internal static let sweptVariable: Swift.String = "RULE_README_SWEPT"
    internal static var vocabulary: [Fleet.Repository.Slug] { [.init(owner: Fleet.organization, name: "byte")] }
    public static let kernelRole: Swift.String = "kernel"

    public var fork: Swift.Bool { kind == "fork" }

    public var product: Swift.Bool { kind == "product" }

    package init(
        _ row: Fleet.Inventory.Row?,
        stated: Swift.String = "",
        roles: Fleet.Roles = .init(),
        in inventory: Fleet.Inventory? = nil
    ) {
        guard let row else {
            self.init(kind: stated, published: false)
            return
        }
        let kernel = roles.holder(of: Self.kernelRole).map {
            $0.description.lowercased() == row.repository.description.lowercased()
        }
        self.init(
            kind: row.kind ?? "",
            published: row.published,
            platform: row.platform || row.layer != nil || kernel == true,
            layer: row.layer ?? (kernel == true ? .kernel : nil),
            namespaces: inventory.map { $0.namespaces(of: row.repository.name) },
            neighbours: row.kind == Fleet.Kind.standard.name ? inventory?.neighbours(of: row.repository.name) ?? [] : [],
            title: row.repository.title(in: Fleet.interfaces),
            publication: row.repository.publication(in: Fleet.interfaces),
            original: row.upstream.flatMap(Fleet.Repository.Slug.init(remote:)),
            embedded: Fleet.Repository.Embedded(row),
            beneath: inventory.map { inventory in
                let own = row.repository.description.lowercased()
                return Swift.Set(Self.vocabulary.filter { inventory.foundation(of: $0).contains(own) }.map { $0.name })
            } ?? [],
            swept: row.swept
        )
    }

    public init(environment read: (Swift.String) -> Swift.String?) {
        self.init(
            kind: read(Self.kindVariable) ?? "",
            published: read(Self.visibilityVariable) != "private",
            defaults: read(Self.defaultsVariable).map { listed in
                Swift.Set(listed.split(separator: ",").map(Swift.String.init))
            },
            platform: read(Self.platformVariable) == "true",
            layer: read(Self.layerVariable).flatMap(Fleet.Repository.Layer.init(rawValue:)),
            namespaces: read(Self.namespacesVariable).map { listed in
                Swift.Set(listed.split(separator: ",").map(Swift.String.init))
            },
            neighbours: Swift.Set((read(Self.neighboursVariable) ?? "").split(separator: ",").map(Swift.String.init)),
            title: read(Self.titleVariable),
            publication: read(Self.publicationVariable).map { $0.split(separator: ",").map(Swift.String.init) },
            original: read(Self.originalVariable).flatMap { Fleet.Repository.Slug($0) },
            embedded: read(Self.embeddedVariable).map { Fleet.Repository.Embedded(rawValue: $0) },
            beneath: Swift.Set((read(Self.beneathVariable) ?? "").split(separator: ",").map(Swift.String.init)),
            swept: read(Self.sweptVariable) == "true"
        )
    }

    public func with(defaults: Swift.Set<Swift.String>?) -> Self {
        Self(
            kind: kind,
            published: published,
            defaults: defaults,
            platform: platform,
            layer: layer,
            namespaces: namespaces,
            neighbours: neighbours,
            title: title,
            publication: publication,
            upstream: upstream,
            original: original,
            embedded: embedded,
            beneath: beneath,
            swept: swept
        )
    }

    public func with(title: Swift.String?, publication: [Swift.String]? = nil) -> Self {
        Self(
            kind: kind,
            published: published,
            defaults: defaults,
            platform: platform,
            layer: layer,
            namespaces: namespaces,
            neighbours: neighbours,
            title: title,
            publication: publication,
            upstream: upstream,
            original: original,
            embedded: embedded,
            beneath: beneath,
            swept: swept
        )
    }

    public func with(upstream: Upstream?) -> Self {
        Self(
            kind: kind,
            published: published,
            defaults: defaults,
            platform: platform,
            layer: layer,
            namespaces: namespaces,
            neighbours: neighbours,
            title: title,
            publication: publication,
            upstream: upstream,
            original: original,
            embedded: embedded,
            beneath: beneath,
            swept: swept
        )
    }

    public var environment: [Swift.String: Swift.String] {
        var variables = [Self.kindVariable: kind, Self.visibilityVariable: published ? "public" : "private"]
        if let defaults { variables[Self.defaultsVariable] = defaults.sorted().joined(separator: ",") }
        if platform { variables[Self.platformVariable] = "true" }
        if let layer { variables[Self.layerVariable] = layer.rawValue }
        if let namespaces { variables[Self.namespacesVariable] = namespaces.sorted().joined(separator: ",") }
        if !neighbours.isEmpty { variables[Self.neighboursVariable] = neighbours.sorted().joined(separator: ",") }
        if let title { variables[Self.titleVariable] = title }
        if let publication { variables[Self.publicationVariable] = publication.joined(separator: ",") }
        if let original { variables[Self.originalVariable] = original.description }
        if let embedded { variables[Self.embeddedVariable] = embedded.rawValue }
        if !beneath.isEmpty { variables[Self.beneathVariable] = beneath.sorted().joined(separator: ",") }
        if swept { variables[Self.sweptVariable] = "true" }
        return variables
    }
}
