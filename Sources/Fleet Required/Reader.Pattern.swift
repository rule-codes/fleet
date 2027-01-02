#if Command
    import SwiftSyntax

    extension Reader {
        struct Pattern {
            let name: Swift.String
            let count: Swift.Int
            let bound: [Swift.String: Swift.Int]
        }
    }

    extension Reader.Pattern {
        init?(_ pattern: PatternSyntax) {
            let outer = pattern.as(ValueBindingPatternSyntax.self)
            guard let expression = (outer?.pattern ?? pattern).as(ExpressionPatternSyntax.self)?.expression else { return nil }
            if let member = expression.as(MemberAccessExprSyntax.self), member.base == nil {
                self.init(name: Reader.plain(member.declName.baseName), count: 0, bound: [:])
                return
            }
            guard let call = expression.as(FunctionCallExprSyntax.self), let member = call.calledExpression.as(MemberAccessExprSyntax.self),
                member.base == nil
            else { return nil }
            var bound: [Swift.String: Swift.Int] = [:]
            for (position, argument) in call.arguments.enumerated() {
                let value = argument.expression
                if value.is(DiscardAssignmentExprSyntax.self) { continue }
                let token: TokenSyntax?
                if let inner = value.as(PatternExprSyntax.self)?.pattern.as(ValueBindingPatternSyntax.self) {
                    token = inner.pattern.as(IdentifierPatternSyntax.self)?.identifier
                } else if outer != nil {
                    token =
                        value.as(PatternExprSyntax.self)?.pattern.as(IdentifierPatternSyntax.self)?.identifier
                        ?? value.as(DeclReferenceExprSyntax.self)?.baseName
                } else {
                    return nil
                }
                guard let token else { return nil }
                bound[Reader.plain(token)] = position
            }
            self.init(name: Reader.plain(member.declName.baseName), count: call.arguments.count, bound: bound)
        }
    }
#endif
