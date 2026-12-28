#if Command
    package import Fleet

    extension Fleet.Readme {
        static let independent: Swift.String = "An independent implementation of "

        static let unaffiliated: Swift.String = "Not affiliated with"

        static let unassociated: Swift.String = "This package is not in any way associated with"

        static func isIndependence(_ line: Swift.Substring) -> Swift.Bool {
            if line.hasPrefix(independent) { return line.contains(" \(unaffiliated)") || line.contains(", not in any way associated with") }
            return line.hasPrefix(unassociated) || (line.hasPrefix(unaffiliated) && line.contains("endorsed by"))
        }

        package static func independence(of repository: Fleet.Repository.Slug, row: Fleet.Inventory.Row?, manifest: Manifest) -> Swift.String? {
            if let vendor = row?.vendor, !vendor.isEmpty { return unofficial(vendor) }
            let publisher = Publisher(of: repository.name)
            if repository.owner == Fleet.interfaces, case .company(let company) = publisher { return unofficial(company) }
            guard row?.kind == "standard", let publisher else { return nil }
            let designation = Publisher.isNamespace(repository.name) ? nil : manifest.libraries.first
            switch publisher {
            case .company(let company):
                return "\(unaffiliated) or endorsed by \(company)."

            case .body(let body):
                let opening = designation.map { "\(independent)\($0). " } ?? ""
                return "\(opening)\(unaffiliated), endorsed by or certified by \(body)."

            case .worded(let words):
                return designation.map { "\(independent)\($0), \(words)." } ?? "This package is \(words)."
            }
        }
    }
#endif
