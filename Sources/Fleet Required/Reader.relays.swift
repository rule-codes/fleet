#if Command
    import SwiftSyntax

    extension Reader {
        static func relays(_ node: FunctionDeclSyntax) -> Swift.Bool {
            guard let statements = node.body?.statements, let value = only(statements),
                let call = unwrapped(value).as(FunctionCallExprSyntax.self), call.additionalTrailingClosures.isEmpty
            else { return false }
            let parameters = node.signature.parameterClause.parameters
            return lends(call, parameters) || overloads(call, named: plain(node.name), parameters) || converts(call, parameters)
        }

        static func relays(_ node: InitializerDeclSyntax) -> Swift.Bool {
            guard node.optionalMark != nil, let statements = node.body?.statements, statements.count == 2,
                case .stmt(let statement) = statements.first?.item, let check = statement.as(GuardStmtSyntax.self),
                check.conditions.count == 1, case .optionalBinding(let binding) = check.conditions.first?.condition,
                let bound = binding.pattern.as(IdentifierPatternSyntax.self).map({ plain($0.identifier) }),
                only(check.body.statements)?.is(NilLiteralExprSyntax.self) == true,
                let call = binding.initializer.map({ unwrapped(bare($0.value)) })?.as(FunctionCallExprSyntax.self),
                call.trailingClosure == nil, isOnType(call.calledExpression),
                let last = statements.last, keeps(last, bound)
            else { return false }
            let parameters = node.signature.parameterClause.parameters
            let names = Swift.Set(parameters.map(name))
            var passed: Swift.Set<Swift.String> = []
            for argument in call.arguments {
                guard let name = reference(bare(argument.expression), among: names),
                    argument.label.map({ plain($0) == name }) ?? true, passed.insert(name).inserted
                else { return false }
            }
            return !passed.isEmpty && passed.count == parameters.count && isDistinct(parameters)
        }

        static func relays(_ statements: CodeBlockItemListSyntax, called property: Swift.String) -> Swift.Bool {
            guard let call = only(statements).map(unwrapped)?.as(FunctionCallExprSyntax.self), call.trailingClosure == nil,
                let member = call.calledExpression.as(MemberAccessExprSyntax.self), plain(member.declName.baseName) == property,
                isOnType(call.calledExpression), call.arguments.count == 1, let argument = call.arguments.first, argument.label == nil
            else { return false }
            let value = bare(argument.expression)
            return value.trimmedDescription == "self" || isStored(value)
        }

        static func relays(_ node: SubscriptDeclSyntax) -> Swift.Bool {
            let parameters = node.parameterClause.parameters
            guard parameters.count == 1, let parameter = parameters.first, parameter.firstName.text == "dynamicMember",
                let statements = getter(node.accessorBlock), let access = only(statements)?.as(SubscriptCallExprSyntax.self),
                isStored(access.calledExpression), access.arguments.count == 1, let argument = access.arguments.first,
                argument.label?.text == "keyPath"
            else { return false }
            return reference(argument.expression, among: [name(parameter)]) != nil
        }

        static func lends(_ call: FunctionCallExprSyntax, _ parameters: FunctionParameterListSyntax) -> Swift.Bool {
            guard call.arguments.isEmpty, let member = call.calledExpression.as(MemberAccessExprSyntax.self),
                member.declName.baseName.text.hasPrefix("with"), let base = member.base, isStored(base),
                let closure = call.trailingClosure, let lent = closure.signature?.parameterClause?.as(ClosureShorthandParameterListSyntax.self),
                lent.count == 1, let pointer = lent.first.map({ plain($0.name) }), let value = only(closure.statements),
                let inner = unwrapped(value).as(FunctionCallExprSyntax.self), inner.trailingClosure == nil, isOnType(inner.calledExpression),
                let first = inner.arguments.first, first.label == nil, reference(bare(first.expression), among: [pointer]) != nil
            else { return false }
            return hands(inner.arguments.dropFirst(), parameters)
        }

        static func overloads(_ call: FunctionCallExprSyntax, named method: Swift.String, _ parameters: FunctionParameterListSyntax) -> Swift.Bool {
            guard call.trailingClosure == nil, [method, "self.\(method)"].contains(call.calledExpression.trimmedDescription.filter { $0 != "`" }),
                call.arguments.count == parameters.count
            else { return false }
            var wrapped = 0
            for (argument, parameter) in zip(call.arguments, parameters) {
                var value = bare(argument.expression)
                if let inner = value.as(FunctionCallExprSyntax.self), inner.trailingClosure == nil, inner.arguments.count == 1,
                    let only = inner.arguments.first, only.label == nil, let type = built(inner.calledExpression)?.last,
                    !["Int", "UInt", "Float", "Double", "Bool", "Character", "String", "Array", "Set"].contains(where: type.hasPrefix)
                {
                    value = bare(only.expression)
                    wrapped += 1
                }
                let label = parameter.firstName.text == "_" ? nil : plain(parameter.firstName)
                guard argument.label.map(plain) == label, reference(value, among: [name(parameter)]) != nil else { return false }
            }
            return wrapped == 1
        }

        static func converts(_ call: FunctionCallExprSyntax, _ parameters: FunctionParameterListSyntax) -> Swift.Bool {
            guard call.trailingClosure == nil, isOnType(call.calledExpression), let first = call.arguments.first, first.label == nil,
                let mapping = bare(first.expression).as(FunctionCallExprSyntax.self), mapping.trailingClosure == nil,
                mapping.calledExpression.trimmedDescription == "self.map", mapping.arguments.count == 1,
                let conversion = mapping.arguments.first?.expression.as(MemberAccessExprSyntax.self),
                conversion.declName.baseName.text == "init",
                conversion.declName.argumentNames?.arguments.map(\.name.text) == ["bitPattern"]
            else { return false }
            return hands(call.arguments.dropFirst(), parameters)
        }

        static func hands(_ arguments: some Swift.Sequence<LabeledExprSyntax>, _ parameters: FunctionParameterListSyntax) -> Swift.Bool {
            var passed: Swift.Set<Swift.String> = []
            let names = Swift.Set(parameters.map(name))
            for argument in arguments {
                guard let name = reference(bare(argument.expression), among: names), argument.label.map(plain) == name,
                    passed.insert(name).inserted
                else { return false }
            }
            return passed == names
        }

        static func keeps(_ item: CodeBlockItemSyntax, _ bound: Swift.String) -> Swift.Bool {
            guard case .expr(let expression) = item.item else { return false }
            let value = bare(expression)
            if let sequence = value.as(SequenceExprSyntax.self), case let elements = Swift.Array(sequence.elements), elements.count == 3 {
                return elements[0].trimmedDescription == "self" && elements[1].is(AssignmentExprSyntax.self)
                    && reference(elements[2], among: [bound]) != nil
            }
            guard let call = value.as(FunctionCallExprSyntax.self), call.calledExpression.trimmedDescription == "self.init",
                call.arguments.count == 1, let argument = call.arguments.first
            else { return false }
            return reference(argument.expression, among: [bound]) != nil
        }

        static func isOnType(_ callee: ExprSyntax) -> Swift.Bool {
            callee.as(MemberAccessExprSyntax.self)?.base != nil && path(callee)?.first?.first?.isUppercase == true
        }

        static func isStored(_ expression: ExprSyntax) -> Swift.Bool {
            if let node = expression.as(DeclReferenceExprSyntax.self) { return node.argumentNames == nil && !isType(expression) }
            guard let member = expression.as(MemberAccessExprSyntax.self), member.base?.trimmedDescription == "self" else { return false }
            return member.declName.argumentNames == nil
        }
    }
#endif
