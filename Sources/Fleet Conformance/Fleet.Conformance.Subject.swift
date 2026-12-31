#if Command
    import Product_Macro
    package import Path
    package import Fleet
    package import Fleet_Reason

    extension Fleet.Conformance {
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
            @Default([])
            package let extended: [Swift.String]
            package var declared: Swift.Set<Swift.String> = []
            package var sendableWritten: Swift.Bool = false
            package var written: [Swift.String] = []
            package var secret: Swift.String?
        }
    }

    extension Fleet.Conformance.Subject {
        package var key: Swift.String { Fleet.Conformance.key(name) }

        package var simple: Swift.String {
            key.split(separator: ".").suffix(1).joined()
        }

        package func asks(_ conformance: Fleet.Conformance.Name) -> Swift.Bool {
            !(holdsWeakly || deinitializes || secret != nil) || conformance == .sendable
        }

        package var place: Fleet.Reason.Place {
            .init([file.description, key, "declared Sendable"], code: written.sorted())
        }

        package func declares(_ conformance: Fleet.Conformance.Name) -> Swift.Bool {
            !declared.isDisjoint(with: conformance.declaring)
        }
    }

    extension Fleet.Conformance {
        package static func key(_ written: Swift.String) -> Swift.String {
            var raw = false
            var text = written.filter { character in
                if character == "`" {
                    raw = !raw
                    return false
                }
                return raw || !character.isWhitespace
            }
            while let range = text.firstRange(of: "::") {
                let before = text[..<range.lowerBound].reversed().drop { $0.isLetter || $0.isNumber || $0 == "_" }.reversed()
                text = Swift.String(before) + text[range.upperBound...]
            }
            while text.hasPrefix("Swift.") { text = Swift.String(text.dropFirst("Swift.".count)) }
            return text
        }
    }
#endif
