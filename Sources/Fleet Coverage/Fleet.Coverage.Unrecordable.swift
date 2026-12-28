#if Command
    package import Fleet
    internal import SwiftParser
    internal import SwiftSyntax

    extension Fleet.Coverage {
        package struct Unrecordable: Sendable {
            let spans: [(first: Fleet.Coverage.Position, last: Fleet.Coverage.Position, exception: Exception)]
            let operands: Swift.Set<Fleet.Coverage.Position>

            package init(source: Swift.String) {
                let tree = Parser.parse(source: source)
                let visitor = Visitor(converter: SourceLocationConverter(fileName: "", tree: tree))
                visitor.walk(tree)
                spans = visitor.spans
                operands = visitor.operands
            }
        }
    }

    extension Fleet.Coverage.Unrecordable {
        package func exception(line: Swift.Int, column: Swift.Int) -> Fleet.Coverage.Exception? {
            let position = Fleet.Coverage.Position(line: line, column: column)
            return spans.first { $0.first <= position && position <= $0.last }?.exception
        }

        package func exception(of function: Fleet.Coverage.Function) -> Fleet.Coverage.Exception? {
            if function.name.hasPrefix("implicit closure "),
                operands.contains(Fleet.Coverage.Position(line: function.line, column: function.column))
            {
                return .operand
            }
            return exception(line: function.line, column: function.column)
        }
    }

    extension Fleet.Coverage.Unrecordable {
        private final class Visitor: SyntaxVisitor {
            private static let traps: Swift.Set<Swift.String> = conditions.union(["preconditionFailure", "assertionFailure", "fatalError"])

            private static let conditions: Swift.Set<Swift.String> = ["precondition", "assert"]

            let converter: SourceLocationConverter
            var spans: [(first: Fleet.Coverage.Position, last: Fleet.Coverage.Position, exception: Fleet.Coverage.Exception)] = []
            var operands: Swift.Set<Fleet.Coverage.Position> = []

            init(converter: SourceLocationConverter) {
                self.converter = converter
                super.init(viewMode: .sourceAccurate)
            }

            private func leaveOut(_ node: some SyntaxProtocol, _ exception: Fleet.Coverage.Exception) {
                leaveOut(node.positionAfterSkippingLeadingTrivia, through: node.endPositionBeforeTrailingTrivia, exception)
            }

            private func leaveOut(_ start: AbsolutePosition, through end: AbsolutePosition, _ exception: Fleet.Coverage.Exception) {
                let (start, end) = (converter.location(for: start), converter.location(for: end))
                spans.append((.init(line: start.line, column: start.column), .init(line: end.line, column: end.column), exception))
            }

            private func never(_ type: TypeSyntax?) -> Swift.Bool {
                guard let type else { return false }
                return ["Never", "Swift.Never", "Swift::Never"].contains(type.trimmedDescription)
            }

            override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
                if let end = node.lazy.compactMap(Fleet.Coverage.Endless.end).first {
                    leaveOut(end, through: Swift.max(end, node.endPositionBeforeTrailingTrivia), .endless)
                }
                return .visitChildren
            }

            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                let called =
                    node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text
                    ?? node.calledExpression.as(MemberAccessExprSyntax.self).flatMap {
                        $0.base?.trimmedDescription == "Swift" ? $0.declName.baseName.text : nil
                    }
                if let called, Self.traps.contains(called), let message = node.arguments.dropFirst(Self.conditions.contains(called) ? 1 : 0).first, message.label == nil {
                    leaveOut(message.expression, .trapMessage)
                }
                return .visitChildren
            }

            override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
                if ["||", "&&", "??"].contains(node.operator.text), let next = node.operator.nextToken(viewMode: .sourceAccurate) {
                    let start = converter.location(for: next.positionAfterSkippingLeadingTrivia)
                    operands.insert(Fleet.Coverage.Position(line: start.line, column: start.column))
                }
                return .visitChildren
            }

            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                if never(node.signature.returnClause?.type), let body = node.body { leaveOut(body, .returnsNever) }
                return .visitChildren
            }

            override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
                if never(node.returnClause.type), let accessors = node.accessorBlock { leaveOut(accessors, .returnsNever) }
                return .visitChildren
            }

            override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
                for binding in node.bindings where never(binding.typeAnnotation?.type) {
                    if let accessors = binding.accessorBlock { leaveOut(accessors, .returnsNever) }
                }
                return .visitChildren
            }
        }
    }
#endif
