#if Command
    import Fleet
    import SwiftSyntax

    extension Fleet.Counted.Manifest {
        struct Unset {
            private let functions: [Swift.String: ExprSyntax]
            private let variables: [Swift.String: ExprSyntax]

            init(_ tree: SourceFileSyntax) {
                var functions: [Swift.String: ExprSyntax] = [:]
                var variables: [Swift.String: ExprSyntax] = [:]
                for statement in tree.statements {
                    if let function = statement.item.as(FunctionDeclSyntax.self), let body = function.body?.statements, body.count == 1 {
                        functions[function.name.text] = body.first.flatMap { $0.item.as(ReturnStmtSyntax.self)?.expression ?? $0.item.as(ExprSyntax.self) }
                    } else if let variable = statement.item.as(VariableDeclSyntax.self) {
                        for binding in variable.bindings {
                            guard let name = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
                            variables[name.identifier.text] = binding.initializer?.value
                        }
                    }
                }
                self.functions = functions
                self.variables = variables
            }
        }
    }

    extension Fleet.Counted.Manifest.Unset {
        func holds(_ conditions: ConditionElementListSyntax) -> Swift.Bool? {
            Self.all(
                conditions.map { element in
                    switch element.condition {
                    case .expression(let expression): return holds(expression, within: 8)
                    case .optionalBinding(let binding): return binding.initializer.map { isAbsent($0.value, within: 8) } == true ? false : nil
                    case .availability, .matchingPattern: return nil
                    }
                }
            )
        }

        private func holds(_ expression: ExprSyntax, within depth: Swift.Int) -> Swift.Bool? {
            guard depth > 0 else { return nil }
            if let literal = expression.as(BooleanLiteralExprSyntax.self) { return literal.literal.text == "true" }
            if let negated = expression.as(PrefixOperatorExprSyntax.self), negated.operator.text == "!" {
                return holds(negated.expression, within: depth - 1).map { !$0 }
            }
            if let tuple = expression.as(TupleExprSyntax.self), tuple.elements.count == 1, let inner = tuple.elements.first {
                return holds(inner.expression, within: depth - 1)
            }
            if let sequence = expression.as(SequenceExprSyntax.self) { return holds(Swift.ArraySlice(sequence.elements), within: depth - 1) }
            if let call = expression.as(FunctionCallExprSyntax.self), let name = call.calledExpression.as(DeclReferenceExprSyntax.self) {
                return functions[name.baseName.text].flatMap { holds($0, within: depth - 1) }
            }
            return expression.as(DeclReferenceExprSyntax.self).flatMap { variables[$0.baseName.text] }.flatMap { holds($0, within: depth - 1) }
        }

        private func holds(_ parts: Swift.ArraySlice<ExprSyntax>, within depth: Swift.Int) -> Swift.Bool? {
            for name in ["||", "&&"] {
                let sides = parts.split { Self.operation($0) == name }
                guard sides.count > 1 else { continue }
                let values = sides.map { holds($0, within: depth) }
                return name == "&&" ? Self.all(values) : Self.all(values.map { $0.map { !$0 } }).map { !$0 }
            }
            if parts.count == 1 { return parts.first.flatMap { holds($0, within: depth) } }
            guard parts.count == 3, let first = parts.first, let last = parts.last, let compared = parts.dropFirst().first.flatMap(Self.operation),
                compared == "==" || compared == "!="
            else { return nil }
            let absent = (isAbsent(first, within: depth), isAbsent(last, within: depth))
            guard absent.0 || absent.1 else { return nil }
            let other = absent.0 ? last : first
            guard other.is(NilLiteralExprSyntax.self) || other.is(StringLiteralExprSyntax.self) else { return nil }
            return other.is(NilLiteralExprSyntax.self) == (compared == "==")
        }

        private func isAbsent(_ expression: ExprSyntax, within depth: Swift.Int) -> Swift.Bool {
            if let read = expression.as(SubscriptCallExprSyntax.self) {
                return read.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "environment"
            }
            guard depth > 0, let name = expression.as(DeclReferenceExprSyntax.self) else { return false }
            return variables[name.baseName.text].map { isAbsent($0, within: depth - 1) } ?? false
        }

        private static func all(_ values: [Swift.Bool?]) -> Swift.Bool? {
            values.contains(false) ? false : values.contains(nil) ? nil : true
        }

        private static func operation(_ expression: ExprSyntax) -> Swift.String? {
            expression.as(BinaryOperatorExprSyntax.self)?.operator.text
        }
    }
#endif
