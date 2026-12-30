#if Command
    package import Compiler
    package import Compiler_Symbol_Graph
    internal import Fleet

    extension Fleet.Fork.Surface {
        package struct Side: Swift.Sendable, Swift.Hashable {
            package var nonsending: Swift.Bool
            package var concise: Swift.Bool
            package var roots: [Swift.String]
            package var groups: [Swift.String: Swift.String]

            package init(
                nonsending: Swift.Bool = false,
                concise: Swift.Bool = false,
                roots: [Swift.String] = [],
                groups: [Swift.String: Swift.String] = [:]
            ) {
                self.nonsending = nonsending
                self.concise = concise
                self.roots = roots
                self.groups = groups
            }
        }
    }

    extension Fleet.Fork.Surface.Side {
        package static func concise(manifest: Swift.String) -> Swift.Bool {
            let modes = Self.values(of: "swiftLanguageModes", in: manifest) + Self.values(of: "swiftLanguageVersions", in: manifest)
            if let modes = modes.first(where: { $0.hasPrefix("[") && $0.contains("]") }) {
                return modes.prefix { $0 != "]" }.contains("6")
            }
            let versions = Self.values(of: "swift-tools-version", in: manifest).map { $0.prefix { $0.isASCII && $0.isNumber } }
            return versions.compactMap { Swift.Int($0) }.first.map { $0 >= 6 } ?? false
        }

        private static func values(of name: Swift.String, in manifest: Swift.String) -> [Swift.Substring] {
            var values: [Swift.Substring] = []
            var rest = manifest[...]
            while let range = rest.firstRange(of: name) {
                rest = rest[range.upperBound...]
                let colon = rest.drop(while: \.isWhitespace)
                if colon.hasPrefix(":") { values.append(colon.dropFirst().drop(while: \.isWhitespace)) }
            }
            return values
        }

        package func declares(_ symbol: Compiler.Symbol) -> Swift.Bool {
            guard symbol.location.hasPrefix("file://") else { return false }
            let path = symbol.location.dropFirst(7)
            return !path.contains("/.build/") && roots.contains { path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
        }
    }
#endif
