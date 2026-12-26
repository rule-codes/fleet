#if Command
    internal import Rule
    import SwiftSyntax

    extension Rule.Conformance {
        final class Marks: SyntaxVisitor {
            var names: Swift.Set<Swift.String> = []

            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                guard Rule.Conformance.key(node.calledExpression.trimmedDescription) == "CPU.Secret.mark" else { return .visitChildren }
                for argument in node.arguments { if let name = Self.name(argument.expression) { names.insert(name) } }
                if let name = Self.assigned(from: node).flatMap(Self.name) { names.insert(name) }
                return .visitChildren
            }

            static func name(_ expression: ExprSyntax) -> Swift.String? {
                if let member = expression.as(MemberAccessExprSyntax.self) {
                    let name = member.declName.baseName.text
                    guard let base = member.base, ["span", "mutableSpan", "bytes"].contains(name) else { return Rule.Conformance.key(name) }
                    return base.trimmedDescription == "self" ? name : Self.name(base)
                }
                return expression.as(DeclReferenceExprSyntax.self).map { Rule.Conformance.key($0.baseName.text) }
            }

            static func assigned(from call: FunctionCallExprSyntax) -> ExprSyntax? {
                var current = call.parent
                while let node = current, !node.is(CodeBlockItemSyntax.self) {
                    if let sequence = node.as(SequenceExprSyntax.self) {
                        let elements = Swift.Array(sequence.elements.prefix(2))
                        if elements.count == 2, elements[1].is(AssignmentExprSyntax.self) { return elements[0] }
                    }
                    current = node.parent
                }
                return nil
            }
        }
    }
#endif
