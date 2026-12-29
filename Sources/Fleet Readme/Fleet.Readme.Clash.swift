#if Command
    package import Package
    package import Fleet

    extension Fleet.Readme {
        package struct Clash: Swift.Sendable, Swift.Hashable {
            package enum Alias: Swift.Sendable, Swift.Hashable {
                case theirs(Swift.String)
                case ours(Swift.String)
                case unknown
            }

            package let other: Fleet.Repository.Slug
            package let module: Swift.String?
            package let alias: Alias
            package let product: Package::Package.Product.Name?

            package init(other: Fleet.Repository.Slug, module: Swift.String?, alias: Alias, product: Package::Package.Product.Name? = nil) {
                self.other = other
                self.module = module
                self.alias = alias
                self.product = product
            }
        }
    }

    extension Fleet.Readme.Clash {
        static let named: Swift.String = "SwiftPM knows a package by the last part of its address"

        static let shared: Swift.String = "Module "

        package init?(_ entry: Swift.Substring) {
            var words = Swift.ArraySlice(entry.split(separator: " "))
            guard let address = words.popFirst(), let other = Fleet.Repository.Slug(address), let module = words.popFirst(), let name = words.popFirst()
            else { return nil }
            let product = words.popFirst()
            guard words.isEmpty else { return nil }
            let alias: Alias =
                if name == "-" {
                    .unknown
                } else if name.hasPrefix("ours:") {
                    .ours(Swift.String(name.dropFirst(5)))
                } else {
                    .theirs(Swift.String(name))
                }
            self.init(
                other: other,
                module: module == "-" ? nil : Swift.String(module),
                alias: alias,
                product: product.map { .init(_unchecked: Swift.String($0)) }
            )
        }

        package static func stated(_ text: Swift.String?, of repository: Fleet.Repository.Slug) throws(Fleet.Error) -> [Self] {
            var clashes: [Self] = []
            for entry in (text ?? "").split(separator: ";") {
                guard let clash = Self(entry) else {
                    throw .configuration("\(repository) states the clash \"\(entry)\", which is not owner/repo Module Alias")
                }
                clashes.append(clash)
            }
            return clashes
        }

        package var package: Swift.String {
            other.name
        }

        package func shares(packageNameOf repository: Fleet.Repository.Slug) -> Swift.Bool {
            package.lowercased() == repository.name.lowercased()
        }

        package static func carried(
            by repository: Fleet.Repository.Slug,
            takes: [Swift.String: [Swift.String]],
            stated: (Swift.String) -> Swift.String?
        ) throws(Fleet.Error) -> [Self] {
            var seen: Swift.Set<Swift.String> = [repository.description]
            var left = takes[repository.description] ?? []
            var carried: Swift.Set<Self> = []
            while let beneath = left.popLast() {
                guard seen.insert(beneath).inserted else { continue }
                left += takes[beneath] ?? []
                guard let below = Fleet.Repository.Slug(beneath) else { continue }
                let clashes = try Self.stated(stated(beneath), of: below)
                carried.formUnion(clashes.filter { !$0.shares(packageNameOf: below) })
            }
            func order(_ clash: Self) -> (Swift.String, Swift.String) { (clash.module ?? "", clash.other.description) }
            return carried.sorted { order($0) < order($1) }
        }
    }
#endif
