#if Command
    package import Fleet

    extension Fleet.CI.Canon {
        package struct Gitignore: Sendable, Equatable {

            package let text: String

            package init(_ text: String) {
                self.text = text
            }
        }
    }

    extension Fleet.CI.Canon.Gitignore {
        package static let terminator = "# ========== END CANONICAL =========="

        package var isGenerated: Bool {
            text.firstRange(of: Self.terminator) != nil
        }

        package var generatedPrefix: String? {
            guard let range = text.firstRange(of: Self.terminator) else { return nil }
            return String(text[..<range.upperBound]) + "\n"
        }

        package func written(over current: Fleet.CI.Canon.Gitignore?) -> String? {
            guard let prefix = generatedPrefix else { return nil }
            guard let current else { return prefix }
            guard let held = current.generatedPrefix else { return nil }
            let text = prefix + String(current.text.dropFirst(held.count))
            return text == current.text ? nil : text
        }
    }
#endif
