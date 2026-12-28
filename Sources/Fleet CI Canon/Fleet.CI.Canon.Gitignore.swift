#if Command
    internal import Fleet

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
    }
#endif
