#if Command
    import Fleet
    import SwiftParser
    import SwiftSyntax

    final class Signs: SyntaxVisitor {
        var expects = false
        var refuses = false
        var compares = false
        var tests = false

        override func visit(_ node: AttributeSyntax) -> SyntaxVisitorContinueKind {
            let name = node.attributeName.trimmedDescription.split(separator: ".").last
            if name == "Test" || name == "Suite" { tests = true }
            return .visitChildren
        }

        override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
            let name = node.macroName.text
            guard name == "expect" || name == "require" else { return .visitChildren }
            expects = true
            for argument in node.arguments {
                guard let sequence = argument.expression.as(SequenceExprSyntax.self) else { continue }
                for (left, right) in zip(sequence.elements, sequence.elements.dropFirst())
                where Self.isEquality(left) && Self.isWhole(right) || Self.isWhole(left) && Self.isEquality(right) {
                    compares = true
                }
            }
            return .visitChildren
        }

        static func isEquality(_ element: ExprSyntax) -> Swift.Bool { element.as(BinaryOperatorExprSyntax.self)?.operator.text == "==" }

        static func isWhole(_ element: ExprSyntax) -> Swift.Bool { element.is(StringLiteralExprSyntax.self) || element.is(ArrayExprSyntax.self) }

        override func visit(_ node: NilLiteralExprSyntax) -> SyntaxVisitorContinueKind {
            refuses = true
            return .visitChildren
        }

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            let called = node.calledExpression
            let name = called.as(DeclReferenceExprSyntax.self)?.baseName.text ?? called.as(MemberAccessExprSyntax.self)?.declName.baseName.text ?? ""
            if name.hasPrefix("expect") || name.hasPrefix("assert") || name == "confirmation" || called.trimmedDescription == "Issue.record" { expects = true }
            if name.contains("Snapshot") || name == "snapshot" {
                expects = true
                compares = true
            }
            return .visitChildren
        }
    }
#endif
