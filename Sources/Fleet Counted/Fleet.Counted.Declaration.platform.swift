#if Command
    import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Counted.Declaration {
        package static func platform(_ condition: Swift.String, enabling traits: Swift.Set<Swift.String>) -> Swift.String? {
            let enabled = Enabled(traits).rewrite(Parser.parse(source: condition)).description
            return isPlatform(enabled, literals: true) ? enabled : nil
        }
    }

    final class Enabled: SyntaxRewriter {
        let traits: Swift.Set<Swift.String>

        init(_ traits: Swift.Set<Swift.String>) {
            self.traits = traits
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
            guard node.argumentNames == nil, traits.contains(node.baseName.text) else { return ExprSyntax(node) }
            let literal = BooleanLiteralExprSyntax(literal: .keyword(.true))
            return ExprSyntax(literal.with(\.leadingTrivia, node.leadingTrivia).with(\.trailingTrivia, node.trailingTrivia))
        }

        override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax { ExprSyntax(node) }
    }
#endif
