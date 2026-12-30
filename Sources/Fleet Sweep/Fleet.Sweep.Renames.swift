#if Command
    package import Fleet

    extension Fleet.Sweep {
        package struct Renames: Swift.Sendable, Swift.Equatable {
            package let present: [Swift.String: Fleet.Repository.Slug]

            package init(_ present: [Swift.String: Fleet.Repository.Slug] = [:]) {
                self.present = Swift.Dictionary(present.sorted { $0.key < $1.key }.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
            }
        }
    }

    extension Fleet.Sweep.Renames {
        package func manifest(_ text: Swift.String) -> Swift.String {
            var packages: [Swift.String: Swift.String] = [:]
            var written: [Swift.String] = []
            for part in text.split(separator: "\"", omittingEmptySubsequences: false).map(Swift.String.init) {
                guard let host = ["github.com/", "github.com:"].first(where: { part.contains($0) }), let range = part.firstRange(of: host) else {
                    written.append(part)
                    continue
                }
                let path = part[range.upperBound...]
                let suffix = path.hasSuffix(".git") ? ".git" : ""
                let former = path.dropLast(suffix.count).lowercased()
                guard let slug = present[former] else {
                    written.append(part)
                    continue
                }
                written.append("\(part[..<range.upperBound])\(slug)\(suffix)")
                packages[Swift.String(former.drop { $0 != "/" }.dropFirst())] = slug.name
            }
            var named: [Swift.String] = []
            for part in written {
                let label = named.last.map { Swift.String($0.reversed().drop { $0.isWhitespace }.reversed()) }
                let isName = label?.hasSuffix("package:") == true || label?.hasSuffix(".package(name:") == true
                named.append(isName ? packages[part.lowercased()] ?? part : part)
            }
            return named.joined(separator: "\"")
        }
    }
#endif
