#if Command
    package import Byte
    import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Source {
        package enum Literals {}
    }

    extension Fleet.Source.Literals {
        private static let removable: [(character: Swift.String, code: Swift.String)] = [
            ("\u{AD}", "00AD"), ("\u{200B}", "200B"), ("\u{200C}", "200C"), ("\u{2060}", "2060"), ("\u{FEFF}", "FEFF"),
        ]

        package static func altered(_ before: [Byte], to after: [Byte]) -> Swift.Bool {
            var remaining = Swift.ArraySlice(values(in: before))
            for value in values(in: after) {
                remaining = remaining.drop { $0 != value }
                guard remaining.popFirst() != nil else { return true }
            }
            return false
        }

        package static func escaped(_ contents: [Byte]) -> [Byte] {
            guard let source = Swift.String(validating: contents, as: Swift.UTF8.self) else { return contents }
            return Parser.parse(source: source).tokens(viewMode: .sourceAccurate).flatMap { token in
                guard let segment = token.parent, segment.is(StringSegmentSyntax.self),
                    let literal = segment.parent?.parent?.as(StringLiteralExprSyntax.self)
                else { return [Byte](bitPatterns: token.syntaxTextBytes) }
                let text = escaped(token.text, pounds: literal.openingPounds?.text ?? "")
                return [Byte](utf8: token.leadingTrivia.description) + text + [Byte](utf8: token.trailingTrivia.description)
            }
        }

        private static func escaped(_ text: Swift.String, pounds: Swift.String) -> [Byte] {
            var result: [Byte] = []
            var rest = [Byte](utf8: text)[...]
            while let byte = rest.first {
                if let found = removable.first(where: { rest.starts(with: [Byte](utf8: $0.character)) }) {
                    result += [Byte](utf8: "\\\(pounds)u{\(found.code)}")
                    rest = rest.dropFirst(found.character.utf8.count)
                } else {
                    result.append(byte)
                    rest = rest.dropFirst()
                }
            }
            return result
        }

        private static func values(in contents: [Byte]) -> [Swift.String] {
            let visitor = Visitor()
            visitor.walk(Parser.parse(source: Swift.String(decoding: contents, as: Swift.UTF8.self)))
            return visitor.values
        }
    }

    extension Fleet.Source.Literals {
        private final class Visitor: SyntaxVisitor {
            var values: [Swift.String] = []

            init() {
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
                var value = ""
                for segment in node.segments {
                    guard let piece = segment.as(StringSegmentSyntax.self) else {
                        value += "\u{0}"
                        continue
                    }
                    value += piece.content.text
                }
                values.append(value)
                return .visitChildren
            }

            override func visit(_ node: RegexLiteralExprSyntax) -> SyntaxVisitorContinueKind {
                values.append(node.trimmedDescription)
                return .visitChildren
            }
        }
    }
#endif
