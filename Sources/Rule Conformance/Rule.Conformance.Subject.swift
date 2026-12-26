#if Command
    import Product_Macro
    package import Path
    package import Rule
    package import Rule_Reason

    extension Rule.Conformance {
        @Memberwise
        package struct Subject: Sendable, Hashable {
            package let name: Swift.String
            package let kind: Kind
            package let file: Path::Path
            @Default(false)
            package let frozen: Swift.Bool
            @Default([])
            package let parameters: [Swift.String]?
            @Default(true)
            package let inhabited: Swift.Bool
            @Default(nil)
            package let condition: Swift.String?
            @Default(nil)
            package let clause: Swift.Int?
            @Default(nil)
            package let nested: Swift.String?
            @Default(false)
            package let holdsWeakly: Swift.Bool
            @Default(false)
            package let deinitializes: Swift.Bool
            package var declared: Swift.Set<Swift.String> = []
            package var sendableWritten: Swift.Bool = false
            package var written: [Swift.String] = []
            package var secret: Swift.String?
        }
    }

    extension Rule.Conformance.Subject {
        package var key: Swift.String { Rule.Conformance.key(name) }

        package var simple: Swift.String {
            Swift.String(key.split(separator: ".").last ?? "")
        }

        package func asks(_ conformance: Rule.Conformance.Name) -> Swift.Bool {
            !(holdsWeakly || deinitializes || secret != nil) || conformance == .sendable
        }

        package var place: Rule.Reason.Place {
            .init([file.description, key, "declared Sendable"], code: written.sorted())
        }

        package func declares(_ conformance: Rule.Conformance.Name) -> Swift.Bool {
            !declared.isDisjoint(with: conformance.declaring)
        }
    }

    extension Rule.Conformance {
        package static func key(_ written: Swift.String) -> Swift.String {
            var raw = false
            var text = written.filter { character in
                if character == "`" {
                    raw.toggle()
                    return false
                }
                return raw || !character.isWhitespace
            }
            while let range = text.firstRange(of: "::") {
                let start = text[..<range.lowerBound].lastIndex { !($0.isLetter || $0.isNumber || $0 == "_") }
                let from = start.map { text.index(after: $0) } ?? text.startIndex
                text.removeSubrange(from..<range.upperBound)
            }
            while text.hasPrefix("Swift.") { text.removeFirst(6) }
            return text
        }
    }
#endif
