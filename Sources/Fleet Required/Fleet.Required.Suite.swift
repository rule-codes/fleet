#if Command
    internal import Fleet

    extension Fleet.Required {
        package struct Suite: Hashable, Sendable {
            package let constraints: [Swift.String]

            package init?(demangled text: Swift.String) {
                var open: [Swift.Character] = []
                var clause: Swift.String?
                var generics: Swift.String?
                var isCalled = false
                var isClosed = false
                var previous: Swift.Character?
                for index in text.indices {
                    let character = text[index]
                    let follows = isClosed
                    isClosed = false
                    switch character {
                    case "(" where open.isEmpty && !text[index...].hasPrefix("(extension in "):
                        if !isCalled, follows { generics = clause }
                        isCalled = true
                        open.append(character)

                    case "<" where open.isEmpty:
                        clause = ""
                        open.append(character)

                    case "<", "(", "[": open.append(character)
                    case ">" where previous == "-": break

                    case ">", ")", "]":
                        guard open.popLast() != nil else { return nil }
                        isClosed = character == ">" && open.isEmpty

                    default: break
                    }
                    if !open.isEmpty { clause?.append(character) }
                    previous = character
                }
                guard let generics, let clause = generics.firstRange(of: " where "), let result = Self.result(in: text)?.drop(while: { $0 == " " })
                else { return nil }
                guard result == "Swift.Bool" || result == "Swift.String?" || result.hasPrefix("[") || result.hasSuffix("Conformance.Violation?") else { return nil }
                var found: [Swift.String] = []
                for constraint in Self.split(generics[clause.upperBound...]) {
                    guard let colon = constraint.firstRange(of: ": ") else { continue }
                    let subject = constraint[..<colon.lowerBound]
                    let named = constraint[colon.upperBound...]
                    guard subject.allSatisfy(\.isLetter), !named.contains("~") else { continue }
                    found.append(Swift.String(named))
                }
                if found.count > 1 { found.removeAll { $0 == "Swift.Equatable" } }
                guard !found.isEmpty else { return nil }
                constraints = found
            }
        }
    }

    extension Fleet.Required.Suite {
        static func result(in text: Swift.String) -> Swift.Substring? {
            var open: [Swift.Character] = []
            var previous: Swift.Character?
            var found: Swift.Substring?
            for index in text.indices {
                let character = text[index]
                if character == ">", previous == "-" {
                    if open.isEmpty { found = text[index...].dropFirst() }
                } else if "<([".contains(character) {
                    open.append(character)
                } else if ">)]".contains(character) {
                    guard open.popLast() != nil else { return nil }
                }
                previous = character
            }
            return found
        }

        static func type(in text: Swift.String, after mark: Swift.String) -> Swift.Substring? {
            if let result = result(in: text) { return result }
            guard let found = text.firstRange(of: mark) else { return nil }
            return text[found.upperBound...]
        }

        static func split(_ text: Swift.Substring) -> [Swift.String] {
            var open: [Swift.Character] = []
            var previous: Swift.Character?
            var parts: [Swift.String] = []
            var part = ""
            for character in text {
                if "<([".contains(character) { open.append(character) }
                if ")]".contains(character) || character == ">" && previous != "-" { open = open.dropLast() }
                if character == ",", open.isEmpty {
                    parts.append(part)
                    part = ""
                } else if character != " " || !part.isEmpty {
                    part.append(character)
                }
                previous = character
            }
            parts.append(part)
            return parts
        }

        package static func isCandidate(_ identifier: Swift.String) -> Swift.Bool {
            identifier.hasPrefix("s:") && !["s:7Testing", "s:s", "s:S"].contains(where: identifier.hasPrefix)
        }
    }
#endif
