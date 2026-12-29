#if Command
    package import Git
    import Product_Macro
    package import Fleet

    extension Fleet.Readme {
        @Memberwise
        package struct Metadata: Sendable, Hashable {
            package let values: [Swift.String: Swift.String]
        }
    }

    extension Fleet.Readme.Metadata {
        package static let path: Git.Path = ".github/metadata.yaml"

        package init(yaml text: Swift.String) {
            var lines = Swift.ArraySlice(text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.filter { $0 != "\r" } })
            var values: [Swift.String: Swift.String] = [:]
            while let line = lines.popFirst() {
                guard let first = line.first, first != " ", first != "#", first != "-", let colon = line.firstIndex(of: ":")
                else { continue }
                let key = Self.trimmed(line[..<colon])
                let rest = Swift.String(line[line.index(after: colon)...].drop { $0 == " " })
                if rest.hasPrefix(">") || rest.hasPrefix("|") {
                    var block: [Swift.Substring] = []
                    while let next = lines.first, next.first == " " || next.isEmpty {
                        block.append(next.drop { $0 == " " })
                        lines = lines.dropFirst()
                    }
                    values[key] = block.trimmingSuffix(while: \.isEmpty).joined(separator: rest.hasPrefix(">") ? " " : "\n")
                } else {
                    values[key] = Self.scalar(rest)
                }
            }
            self.init(values: values)
        }

        package var description: Swift.String? { values["description"].flatMap { $0.isEmpty ? nil : $0 } }

        package var kind: Swift.String? { values["class"].flatMap { $0.isEmpty ? nil : $0 } }

        package func row(repository: Fleet.Repository.Slug, manifest: Fleet.Readme.Manifest) -> Fleet.Inventory.Row {
            Fleet.Inventory.Row(
                repository: repository,
                owner: repository.owner,
                visibility: values["visibility"] ?? "private",
                kind: kind,
                description: description,
                platforms: manifest.platforms,
                vendor: values["vendor"].flatMap { $0.isEmpty ? nil : $0 },
                clash: values["clash"].flatMap { $0.isEmpty ? nil : $0 }
            )
        }

        static func scalar(_ text: Swift.String) -> Swift.String {
            if text.hasPrefix("'") {
                var value = ""
                var rest = Swift.Substring(text.dropFirst())
                while let character = rest.first {
                    rest = rest.dropFirst()
                    guard character == "'" else {
                        value.append(character)
                        continue
                    }
                    guard rest.first == "'" else { break }
                    value.append("'")
                    rest = rest.dropFirst()
                }
                return value
            }
            if text.hasPrefix("\"") {
                var value = ""
                var rest = Swift.Substring(text.dropFirst())
                while let character = rest.first {
                    rest = rest.dropFirst()
                    if character == "\"" { break }
                    guard character == "\\", let escaped = rest.first else {
                        value.append(character)
                        continue
                    }
                    rest = rest.dropFirst()
                    value.append(escaped == "n" ? "\n" : escaped == "t" ? "\t" : escaped)
                }
                return value
            }
            var plain = Swift.Substring(text)
            var previous: Swift.Character = " "
            for index in text.indices {
                if text[index] == "#", previous == " " {
                    plain = text[..<index]
                    break
                }
                previous = text[index]
            }
            return trimmed(plain)
        }

        static func trimmed(_ text: Swift.Substring) -> Swift.String {
            Swift.String(text.trimmingSuffix { $0 == " " })
        }
    }
#endif
