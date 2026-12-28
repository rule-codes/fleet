#if Command
    package import Git
    extension Fleet.Source.Subject {
        package func linted(generated: Swift.Set<Git.Path>) -> [Git.Path] {
            paths(of: .swift).filter { path in
                !generated.contains(path) && !Self.isWalkerExcluded(path)
            }
        }

        private static let walkerExcludedDirectories: Swift.Set<Swift.Substring> = [
            ".build", ".swiftpm", ".benchmarks", "DerivedData", "Carthage", "Pods",
        ]

        private static func isWalkerExcluded(_ path: Git.Path) -> Swift.Bool {
            path.components.dropLast().contains { component in
                walkerExcludedDirectories.contains(component) || component.hasSuffix(".docc")
            }
        }

        package static func isGenerated(_ bytes: [Swift.UInt8]) -> Swift.Bool {
            var rest = bytes[...]
            if rest.starts(with: [0xEF, 0xBB, 0xBF]) { rest = rest.dropFirst(3) }
            if rest.starts(with: "#!".utf8) { rest = rest.drop { $0 != newline } }
            while true {
                rest = rest.drop { $0 == 0x20 || (0x09...0x0D).contains($0) }
                guard rest.first == slash else { return false }
                let comment = rest.dropFirst()
                if comment.first == slash {
                    let text = comment.prefix { $0 != newline && $0 != carriageReturn }
                    if text.count == directive.count, text.elementsEqual(directive) { return true }
                    rest = comment.dropFirst(text.count)
                } else if comment.first == star {
                    rest = afterBlockComment(comment.dropFirst())
                } else {
                    return false
                }
            }
        }

        private static func afterBlockComment(_ text: Swift.ArraySlice<Swift.UInt8>) -> Swift.ArraySlice<Swift.UInt8> {
            var rest = text
            var depth = 1
            while depth > 0, let byte = rest.popFirst() {
                if byte == slash, rest.first == star {
                    depth &+= 1
                    rest = rest.dropFirst()
                } else if byte == star, rest.first == slash {
                    depth -= 1
                    rest = rest.dropFirst()
                }
            }
            return rest
        }

        private static let directive = Swift.Array("/ swift-format-ignore-file".utf8)
        private static let newline: Swift.UInt8 = 0x0A
        private static let carriageReturn: Swift.UInt8 = 0x0D
        private static let slash: Swift.UInt8 = 0x2F
        private static let star: Swift.UInt8 = 0x2A
    }
#endif
