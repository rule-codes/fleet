#if Command
    import SwiftParser
    import SwiftSyntax

    extension Reader {
        static let methods: Swift.Set<Swift.String> = ["get", "head", "post", "put", "patch", "delete", "connect", "options", "trace"]

        static func route(_ node: VariableDeclSyntax, _ binding: PatternBindingSyntax) -> [Swift.String]? {
            guard node.modifiers.contains(where: { $0.name.text == "static" }),
                binding.pattern.as(IdentifierPatternSyntax.self).map({ plain($0.identifier) }) == "route",
                binding.typeAnnotation.flatMap({ components($0.type) }) == ["HTTP", "Route"],
                let statements = getter(binding.accessorBlock), !statements.isEmpty
            else { return nil }
            var parts: [Swift.String] = []
            for item in statements {
                guard case .expr(let expression) = item.item, isPart(expression, argument: false, &parts) else { return nil }
            }
            return parts
        }

        static func isPart(_ expression: ExprSyntax, argument: Swift.Bool, _ parts: inout [Swift.String]) -> Swift.Bool {
            if let text = expression.as(StringLiteralExprSyntax.self) { return text.representedLiteralValue != nil }
            if expression.is(IntegerLiteralExprSyntax.self) || expression.is(BooleanLiteralExprSyntax.self) { return true }
            if expression.is(KeyPathExprSyntax.self) { return true }
            if let node = expression.as(DeclReferenceExprSyntax.self) { return ["method", "segments"].contains(plain(node.baseName)) }
            if let node = expression.as(MemberAccessExprSyntax.self) {
                guard node.base != nil else { return !argument && methods.contains(plain(node.declName.baseName)) }
                return argument && plain(node.declName.baseName) == "self" || path(expression)?.first == "HTTP"
            }
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, call.additionalTrailingClosures.isEmpty,
                let built = path(call.calledExpression), built.first == "HTTP"
            else { return false }
            parts.append(built.joined(separator: "."))
            return call.arguments.allSatisfy { isPart($0.expression, argument: true, &parts) }
        }
    }
#endif
