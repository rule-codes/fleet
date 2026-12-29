#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension CodeBlockItemSyntax {
        var isElement: Swift.Bool {
            guard let list = parent?.as(CodeBlockItemListSyntax.self), let holder = list.parent else { return false }
            if list.contains(where: { Fleet.Break.Visitor.expression($0).map(Self.isMade) == true }) { return true }
            let owner = holder.is(CodeBlockSyntax.self) ? holder.parent : holder
            guard let owner, !owner.is(ClosureExprSyntax.self) else { return false }
            if let declared = Fleet.Break.Owner(declared: owner) {
                if case .value(_, isBuilt: true) = declared { return true }
                return false
            }
            var current = owner.parent
            while let node = current {
                if let item = node.as(Self.self) { return item.isElement }
                if node.is(ClosureExprSyntax.self) || node.is(CodeBlockItemListSyntax.self) { return false }
                current = node.parent
            }
            return false
        }

        private static func isMade(_ expression: ExprSyntax) -> Swift.Bool {
            if let node = expression.as(TryExprSyntax.self) { return isMade(node.expression) }
            if let node = expression.as(AwaitExprSyntax.self) { return isMade(node.expression) }
            if expression.is(StringLiteralExprSyntax.self) || expression.is(DeclReferenceExprSyntax.self) || expression.is(MemberAccessExprSyntax.self) { return true }
            var current = expression.as(FunctionCallExprSyntax.self)
            while let call = current {
                let called = call.calledExpression.as(GenericSpecializationExprSyntax.self)?.expression ?? call.calledExpression
                let member = called.as(MemberAccessExprSyntax.self)
                if (member?.declName ?? called.as(DeclReferenceExprSyntax.self))?.baseName.text.first?.isUppercase == true { return true }
                current = member?.base?.as(FunctionCallExprSyntax.self)
            }
            return false
        }
    }
#endif
