#if Command
    package import Fleet

    extension Fleet.Sweep {
        package struct Renames: Swift.Sendable, Swift.Equatable {
            package let present: [Swift.String: Fleet.Repository.Slug]

            package init(_ present: [Swift.String: Fleet.Repository.Slug] = [:]) {
                self.present = Swift.Dictionary(present.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
            }
        }
    }

    extension Fleet.Sweep.Renames {
        package func manifest(_ text: Swift.String) -> Swift.String {
            guard !present.isEmpty else { return text }
            var parts = text.split(separator: "\"", omittingEmptySubsequences: false).map(Swift.String.init)
            var packages: [Swift.String: Swift.String] = [:]
            for index in parts.indices {
                let part = parts[index]
                guard let host = part.firstRange(of: "github.com/") ?? part.firstRange(of: "github.com:") else { continue }
                let path = part[host.upperBound...]
                let suffix = path.hasSuffix(".git") ? ".git" : ""
                let former = path.dropLast(suffix.count).lowercased()
                guard let slug = present[former] else { continue }
                parts[index] = "\(part[..<host.upperBound])\(slug)\(suffix)"
                packages[Swift.String(former.drop { $0 != "/" }.dropFirst())] = slug.name
            }
            for index in parts.indices.dropFirst() {
                guard let name = packages[parts[index].lowercased()] else { continue }
                let label = Swift.String(parts[index - 1].reversed().drop { $0.isWhitespace }.reversed())
                if label.hasSuffix("package:") || label.hasSuffix(".package(name:") { parts[index] = name }
            }
            return parts.joined(separator: "\"")
        }
    }
#endif
