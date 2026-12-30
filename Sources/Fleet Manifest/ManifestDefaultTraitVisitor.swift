#if Command
    internal import Lint
    internal import Lint_Place
    internal import Lint_Rule_Scope
    public import SwiftSyntax
    internal import Lint_Rule_Package

    public struct ManifestDefaultTraitVisitor {
        public let defaults: [(position: AbsolutePosition, traits: Swift::Set<Swift::String>?)]

        public init(tree: some SyntaxProtocol) {
            defaults = Lint.Syntax.collect(FunctionCallExprSyntax.self, in: tree).compactMap { node in
                guard let member = node.calledExpression.as(MemberAccessExprSyntax.self),
                    member.declName.baseName.text == "default",
                    let enabled = node.arguments.first(where: { $0.label?.text == "enabledTraits" })
                else { return nil }
                return (node.positionAfterSkippingLeadingTrivia, Self.literals(enabled.expression))
            }
        }
    }

    extension ManifestDefaultTraitVisitor {

        private static func literals(_ expression: ExprSyntax) -> Swift::Set<Swift::String>? {
            guard let array = expression.as(ArrayExprSyntax.self) else { return nil }
            let texts = array.elements.compactMap {
                $0.expression.as(StringLiteralExprSyntax.self).flatMap(\.content)
            }
            guard texts.count == array.elements.count else { return nil }
            return Swift::Set(texts)
        }
    }

    extension ManifestDefaultTraitVisitor: Swift.Sendable {}
#endif
