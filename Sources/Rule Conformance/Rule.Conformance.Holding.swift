#if Command
    internal import Path
    internal import Product_Macro
    package import Rule

    extension Rule.Conformance {
        @Memberwise
        package struct Holding: Sendable, Hashable {
            package let owner: Swift.String
            package let type: Swift.String
        }
    }

    extension Rule.Conformance.Holding {
        package static let marker = "a syntax node is compared by its identity"

        package static func asked(in text: Swift.String, without answered: Swift.Set<Self>) -> (text: Swift.String, lines: [Swift.Int: Self]) {
            let bytes = Swift.Array(text.utf8)
            var output = ""
            var lines: [Swift.Int: Self] = [:]
            var start = 0
            var line = 1
            func write(_ part: Swift.String) {
                output += part
                line += part.utf8.count { $0 == Swift.UInt8(ascii: "\n") }
            }
            for stored in Rule.Conformance.Reading(text, file: "Asked.swift").stored.sorted(by: { $0.end < $1.end }) {
                var seen = answered
                let holdings = stored.types.map { Self(owner: stored.owner, type: $0) }.filter { seen.insert($0).inserted }
                guard !holdings.isEmpty else { continue }
                write(Swift.String(decoding: bytes[start..<stored.end], as: Swift.UTF8.self))
                start = stored.end
                write("\n@available(*, deprecated, message: \"\(marker)\") private static func conformanceNode<T: SwiftSyntax::SyntaxProtocol>(_: T.Type) {}\n")
                write("private static func conformanceNode<T: ~Swift.Copyable & ~Swift.Escapable>(_: T.Type) {}\n")
                write("private static func conformanceNodes() {\n")
                for holding in holdings {
                    lines[line] = holding
                    write("conformanceNode((\(holding.type.split(whereSeparator: \.isNewline).joined(separator: " "))).self)\n")
                }
                write("}\n")
            }
            write(Swift.String(decoding: bytes[start...], as: Swift.UTF8.self))
            return (output, lines)
        }
    }

    extension Rule.Conformance.Reading {
        package func node(of subject: Rule.Conformance.Subject, among nodes: Swift.Set<Rule.Conformance.Holding>) -> Rule.Conformance.Holding? {
            let types = Swift.Dictionary(stored.map { ($0.owner, $0.types) }, uniquingKeysWith: +)
            var owners = [subject.key]
            var next = 0
            while next < owners.count {
                let owner = owners[next]
                next += 1
                for type in types[owner] ?? [] {
                    let holding = Rule.Conformance.Holding(owner: owner, type: type)
                    if nodes.contains(holding) { return holding }
                    guard let own = Self.resolved(type, in: owner, among: types), !equated.contains(own), !owners.contains(own) else { continue }
                    owners.append(own)
                }
            }
            return nil
        }

        private static func resolved(_ type: Swift.String, in owner: Swift.String, among types: [Swift.String: [Swift.String]]) -> Swift.String? {
            let name = Rule.Conformance.key(unspecialized(type))
            var scope = owner.split(separator: ".")
            while !scope.isEmpty {
                let nested = scope.joined(separator: ".") + ".\(name)"
                if types[nested] != nil { return nested }
                scope.removeLast()
            }
            return types[name] == nil ? nil : name
        }

        private static func unspecialized(_ type: Swift.String) -> Swift.String {
            var depth = 0
            return type.filter { character in
                if character == "<" { depth += 1 }
                defer { if character == ">" { depth -= 1 } }
                return depth == 0
            }
        }
    }
#endif
