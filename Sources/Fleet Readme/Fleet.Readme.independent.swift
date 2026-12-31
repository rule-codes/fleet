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

        static func isAffiliation(_ line: Swift.Substring) -> Swift.Bool {
            let words = line.lowercased()
            return words.contains("not affiliated with") || words.contains("not in any way associated")
        }

        package static func states(affiliation readme: Swift.String) -> Swift.Bool {
            var fence = Fence()
            return readme.split(separator: "\n", omittingEmptySubsequences: false).prefix(10).contains { line in
                !fence.holds(line) && isAffiliation(line)
            }
        }

        package static func independence(in readme: Swift.String) -> Swift.String? {
            var fence = Fence()
            for line in readme.split(separator: "\n", omittingEmptySubsequences: false).prefix(10) {
                if fence.holds(line) { continue }
                if isIndependence(line) || line.hasPrefix(vendored) { return Swift.String(line) }
            }
            return nil
        }

        package static func placed(independence line: Swift.String, in readme: Swift.String) -> Swift.String {
            guard !states(affiliation: readme) else { return readme }
            var lines = readme.split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            guard let title = lines.first, title.hasPrefix("# ") else { return "\(line)\n\n\(readme)" }
            lines.removeFirst()
            let body = lines.drop { $0.allSatisfy(\.isWhitespace) }
            return ([title, "", line, ""] + body).joined(separator: "\n")
        }

        package static func independence(of repository: Fleet.Repository.Slug, row: Fleet.Inventory.Row?, manifest: Manifest) -> Swift.String? {
            if let vendor = row?.vendor, !vendor.isEmpty { return unofficial(vendor) }
            let publisher = Fleet.Publisher(of: repository.name)
            if repository.owner == Fleet.interfaces, case .company(let company) = publisher { return unofficial(company) }
            guard row?.kind == "standard", let publisher else { return nil }
            let designation = Fleet.Publisher.isNamespace(repository.name) ? nil : manifest.libraries.first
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
