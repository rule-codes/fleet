#if Command
    import Product_Macro
    package import Path
    package import Fleet

    extension Fleet.Conformance {
        @Memberwise
        package struct Diagnostic: Sendable, Hashable {
            package let file: Path::Path
            package let line: Swift.Int
            package let error: Swift.Bool
            package let message: Swift.String
        }
    }

    extension Fleet.Conformance.Diagnostic {
        package static func all(in output: Swift.String) -> [Self] {
            var seen: Swift.Set<Self> = []
            var found: [Self] = []
            for line in plain(output).split(separator: "\n") {
                for (marker, error) in [(": error: ", true), (": warning: ", false)] {
                    guard let range = line.firstRange(of: marker) else { continue }
                    let place = line[..<range.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
                    guard let column = place.last, Swift.Int(column) != nil, let number = place.dropLast().last.flatMap({ Swift.Int($0) }) else { continue }
                    let file = place.dropLast(2).joined(separator: ":").drop { $0.isWhitespace }
                    guard let path = Path::Path(checking: Swift.String(file)) else { continue }
                    let diagnostic = Self(file: path, line: number, error: error, message: Swift.String(line[range.upperBound...]))
                    if seen.insert(diagnostic).inserted { found.append(diagnostic) }
                }
            }
            return found
        }

        static func plain(_ text: Swift.String) -> Swift.String {
            guard text.contains("\u{1B}") else { return text }
            var result = ""
            var escaping = false
            for character in text {
                if escaping {
                    if character.isLetter { escaping = false }
                    continue
                }
                if character == "\u{1B}" {
                    escaping = true
                    continue
                }
                result.append(character)
            }
            return result
        }

        package func refuses(_ conformance: Fleet.Conformance.Name) -> Swift.Bool {
            message.contains("conform to the '\(conformance.spelled)' protocol") || message.contains("conform to '\(conformance.spelled)'")
                || message.contains("conform to protocol '\(conformance.spelled)'")
        }

        package func withdraws(_ conformance: Fleet.Conformance.Name, of type: Swift.String) -> Swift.Bool {
            let opening = "conformance of '"
            guard message.hasPrefix(opening), let end = message.firstRange(of: "' to '\(conformance.spelled)' is unavailable") else { return false }
            let named = Fleet.Conformance.unspecialized(Swift.String(message[..<end.lowerBound].dropFirst(opening.count)))
            return Fleet.Conformance.parts(named).last.map(Fleet.Conformance.key) == type
        }

        package static func unmet(_ message: Swift.String, given others: [Swift.String] = []) -> Swift.Bool {
            let given = ["Int", "Double", "Never", "String", "UInt", "[Int]", "ContinuousClock"] + others
            let requirement =
                message.contains("does not conform to protocol") || message.contains("be equivalent")
                || message.contains("requires that") || message.contains("is not a member type of")
            return requirement
                && given.contains { name in
                    ["'\(name)'", "'\(name).", "'Swift.\(name)'", "'Swift.\(name)."].contains { message.contains($0) }
                }
        }

        package func qualified(among keys: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            var found: Swift.Set<Swift.String> = []
            for (written, isGeneric) in Self.names(in: message) {
                var trimmed = Swift.Substring(written)
                while let last = trimmed.last, last == "." || last == ":" { trimmed = trimmed.dropLast() }
                guard isGeneric || trimmed.contains(".") || trimmed.contains("::") else { continue }
                let parts = Fleet.Conformance.key(Swift.String(trimmed)).split(separator: ".")
                let tails = sequence(first: Swift.ArraySlice(parts)) { $0.count > 1 ? $0.dropFirst() : nil }.lazy.map { $0.joined(separator: ".") }
                if let key = tails.first(where: keys.contains) { found.insert(key) }
            }
            return found
        }

        static func names(in text: Swift.String) -> [(written: Swift.String, isGeneric: Swift.Bool)] {
            var names: [(written: Swift.String, isGeneric: Swift.Bool)] = []
            var outer: [Swift.String] = []
            var name = (written: "", isGeneric: false)
            for character in text.split(separator: "->").joined(separator: " ") {
                if character.isLetter || character.isNumber || "_.:`".contains(character) {
                    name.written.append(character)
                } else if character == "<" {
                    outer.append(name.written)
                    name = ("", false)
                } else {
                    names.append(name)
                    name = ("", false)
                    if character == ">", let generic = outer.popLast() { name = (generic, true) }
                }
            }
            return names + [name] + outer.map { ($0, true) }
        }

        package var sendableSubject: Swift.String? {
            guard let range = message.firstRange(of: "'Sendable'-conforming ") else { return nil }
            let rest = message[range.upperBound...].drop { $0 != "'" }.dropFirst()
            guard let end = rest.firstIndex(of: "'") else { return nil }
            return Swift.String(rest[..<end])
        }
    }
#endif
