#if Command
    import SwiftSyntax

    extension Reader {
        static func forwards(_ node: FunctionDeclSyntax) -> Swift.String? {
            guard let value = node.body.flatMap({ only($0.statements) }).map(unwrapped) else { return nil }
            let name = plain(node.name)
            let parameters = Swift.Array(node.signature.parameterClause.parameters)
            if node.modifiers.contains(where: { $0.name.text == "static" }) { return compares(value, by: name, parameters) }
            guard let call = value.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, call.additionalTrailingClosures.isEmpty,
                let member = call.calledExpression.as(MemberAccessExprSyntax.self), member.declName.argumentNames == nil, let base = member.base
            else { return nil }
            let arguments = Swift.Array(call.arguments)
            if name == "hash", plain(member.declName.baseName) == "combine" { return hashes(base, arguments, parameters) }
            guard plain(member.declName.baseName) == name, matches(arguments, parameters) else { return nil }
            return property(base, besides: parameters)
        }

        static func forwards(_ statements: CodeBlockItemListSyntax, called property: Swift.String) -> Swift.String? {
            guard let member = only(statements).map(unwrapped)?.as(MemberAccessExprSyntax.self), plain(member.declName.baseName) == property,
                member.declName.argumentNames == nil, let base = member.base
            else { return nil }
            return Self.property(base, besides: [])
        }

        static func forwards(_ node: SubscriptDeclSyntax) -> Swift.String? {
            let parameters = Swift.Array(node.parameterClause.parameters)
            guard let statements = getter(node.accessorBlock),
                let access = only(statements).map(unwrapped)?.as(SubscriptCallExprSyntax.self), access.trailingClosure == nil,
                access.arguments.count == parameters.count
            else { return nil }
            for (argument, parameter) in zip(access.arguments, parameters) {
                let label = parameter.secondName == nil || parameter.firstName.text == "_" ? nil : plain(parameter.firstName)
                guard argument.label.map(plain) == label, reference(bare(argument.expression), among: [name(parameter)]) != nil else { return nil }
            }
            return property(access.calledExpression, besides: parameters)
        }

        static func property(_ expression: ExprSyntax, besides parameters: [FunctionParameterSyntax]) -> Swift.String? {
            if let node = expression.as(DeclReferenceExprSyntax.self), node.argumentNames == nil {
                let found = plain(node.baseName)
                return parameters.contains { name($0) == found } ? nil : found
            }
            guard let member = expression.as(MemberAccessExprSyntax.self), member.base?.trimmedDescription == "self",
                member.declName.argumentNames == nil
            else { return nil }
            return plain(member.declName.baseName)
        }

        static func matches(_ arguments: [LabeledExprSyntax], _ parameters: [FunctionParameterSyntax]) -> Swift.Bool {
            guard arguments.count == parameters.count else { return false }
            return zip(arguments, parameters).allSatisfy { argument, parameter in
                let label = parameter.firstName.text == "_" ? nil : plain(parameter.firstName)
                return argument.label.map(plain) == label && reference(bare(argument.expression), among: [name(parameter)]) != nil
            }
        }

        static func hashes(_ hasher: ExprSyntax, _ arguments: [LabeledExprSyntax], _ parameters: [FunctionParameterSyntax]) -> Swift.String? {
            guard parameters.count == 1, let into = parameters.first, into.firstName.text == "into",
                reference(hasher, among: [name(into)]) != nil, arguments.count == 1, let only = arguments.first, only.label == nil
            else { return nil }
            return property(bare(only.expression), besides: parameters)
        }

        static func compares(_ value: ExprSyntax, by operation: Swift.String, _ parameters: [FunctionParameterSyntax]) -> Swift.String? {
            guard ["==", "<", "<=", ">", ">="].contains(operation), parameters.count == 2,
                let sequence = value.as(SequenceExprSyntax.self), case let elements = Swift.Array(sequence.elements), elements.count == 3,
                elements[1].as(BinaryOperatorExprSyntax.self)?.operator.text == operation,
                let left = elements[0].as(MemberAccessExprSyntax.self), let right = elements[2].as(MemberAccessExprSyntax.self),
                let first = left.base, reference(first, among: [name(parameters[0])]) != nil,
                let second = right.base, reference(second, among: [name(parameters[1])]) != nil,
                left.declName.argumentNames == nil, right.declName.argumentNames == nil,
                plain(left.declName.baseName) == plain(right.declName.baseName)
            else { return nil }
            return plain(left.declName.baseName)
        }
    }
#endif
