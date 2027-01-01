#if Command
    package import Byte
    import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Source {
        package struct Imports {
            private let found: [Import]

            init(_ tree: SourceFileSyntax) {
                let visitor = Visitor(converter: .init(fileName: "", tree: tree))
                visitor.walk(tree)
                found = visitor.found
            }
        }
    }

    extension Fleet.Source.Imports {
        package init(_ text: Swift.String) {
            self.init(Parser.parse(source: text))
        }

        package func repeats(line: Swift.Int) -> Swift.Bool {
            found.enumerated().contains { one in
                one.element.lines.contains(line)
                    && found.enumerated().contains { other in
                        other.offset != one.offset && (other.element.covers(one.element) || one.element.covers(other.element))
                    }
            }
        }

        package static func lost(from before: [Byte], to after: [Byte]) -> Swift.Bool {
            let kept = Self(Swift.String(decoding: after, as: Swift.UTF8.self)).found
            return Self(Swift.String(decoding: before, as: Swift.UTF8.self)).found.contains { original in
                !kept.contains { $0.covers(original) && original.words.isSubset(of: $0.words) }
            }
        }
    }

    extension Fleet.Source.Imports {
        fileprivate struct Import {
            let path: [Swift.String]
            let words: Swift.Set<Swift.String>
            let conditions: Swift.Set<Swift.String>
            let lines: Swift.ClosedRange<Swift.Int>
        }

        private final class Visitor: SyntaxVisitor {
            let converter: SourceLocationConverter
            var found: [Import] = []

            init(converter: SourceLocationConverter) {
                self.converter = converter
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
                let first = converter.location(for: node.positionAfterSkippingLeadingTrivia).line
                let last = converter.location(for: node.endPositionBeforeTrailingTrivia).line
                found.append(
                    .init(
                        path: node.path.map(\.name.text),
                        words: Swift.Set(node.attributes.map(\.trimmedDescription) + node.modifiers.map(\.trimmedDescription)),
                        conditions: Self.conditions(of: Syntax(node)),
                        lines: first...Swift.max(first, last)
                    )
                )
                return .skipChildren
            }

            private static func conditions(of node: Syntax) -> Swift.Set<Swift.String> {
                var conditions: Swift.Set<Swift.String> = []
                var next: Syntax? = node
                while let ancestor = next {
                    next = ancestor.parent
                    guard let clause = ancestor.as(IfConfigClauseSyntax.self), let clauses = clause.parent?.as(IfConfigClauseListSyntax.self)
                    else { continue }
                    for earlier in clauses.prefix(while: { $0.id != clause.id }) {
                        if let condition = earlier.condition { conditions.insert("!(\(condition.trimmedDescription))") }
                    }
                    if let condition = clause.condition { conditions.insert(condition.trimmedDescription) }
                }
                return conditions
            }
        }
    }

    extension Fleet.Source.Imports.Import {
        fileprivate func covers(_ other: Self) -> Swift.Bool {
            other.path.starts(with: path) && conditions.isSubset(of: other.conditions)
        }
    }
#endif
