#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Required {
        struct Forced {
            let name: Swift.String
            let parameters: [Swift.String]
            let isUnconstrained: Swift.Bool
            let holds: [Swift.String: Swift.String]
        }
    }

    extension Fleet.Required.Forced {
        init?(_ type: Compiler.Symbol, cases: [Compiler.Symbol]) {
            guard type.kind == "enum", let name = type.components.last,
                let clause = Self.declaration(type.declaration, as: EnumDeclSyntax.self)?.genericParameterClause
            else { return nil }
            let parameters = clause.parameters.map(\.name.text)
            var held: [Swift.String] = []
            var holds: [Swift.String: Swift.String] = [:]
            held.reserveCapacity(cases.count)
            for entry in cases {
                let member = Self.declaration("enum E { \(entry.declaration) }", as: EnumDeclSyntax.self)?.memberBlock.members.first
                guard let element = member?.decl.as(EnumCaseDeclSyntax.self)?.elements.first, let values = element.parameterClause?.parameters,
                    values.count == 1, let value = values.first
                else { return nil }
                held.append(value.type.trimmedDescription)
                holds[element.name.text.filter { $0 != "`" }] = value.type.trimmedDescription
            }
            guard held.count == parameters.count, Swift.Set(held) == Swift.Set(parameters) else { return nil }
            self.init(name: name, parameters: parameters, isUnconstrained: type.constraints.isEmpty, holds: holds)
        }

        static func declaration<Declaration: SyntaxProtocol>(_ text: Swift.String, as type: Declaration.Type) -> Declaration? {
            Parser.parse(source: text).statements.first.flatMap { Syntax($0.item).as(type) }
        }
    }

    extension Fleet.Required.Forced {
        func leaves(oneWay function: Compiler.Symbol) -> Swift.Bool {
            guard function.requirements.isEmpty, let node = Self.declaration(function.declaration, as: FunctionDeclSyntax.self) else { return false }
            let generics = node.genericParameterClause?.parameters.map(\.name.text) ?? []
            guard Swift.Set(generics).isDisjoint(with: parameters) else { return false }
            let effect = node.signature.effectSpecifiers?.throwsClause
            guard effect == nil || effect?.throwsSpecifier.text == "throws" && effect?.type != nil else { return false }
            let failure = effect?.type?.trimmedDescription
            guard failure.map(generics.contains) ?? true, function.constraints.allSatisfy({ $0 == failure.map { "\($0): Error" } }) else { return false }
            var handlers: [Swift.String: TypeSyntax] = [:]
            var values = Self.isStatic(node.modifiers) ? 0 : 1
            for parameter in node.signature.parameterClause.parameters {
                guard parameter.ellipsis == nil, let type = Self.bare(parameter.type) else { return false }
                if isWhole(type, of: parameters) {
                    values += 1
                    continue
                }
                guard let closure = type.as(FunctionTypeSyntax.self), closure.parameters.count == 1, let taken = closure.parameters.first,
                    let input = Self.bare(taken.type)?.trimmedDescription, parameters.contains(input)
                else { return false }
                let thrown = closure.effectSpecifiers?.throwsClause
                guard thrown == nil || failure != nil && thrown?.type?.trimmedDescription == failure else { return false }
                guard handlers.updateValue(closure.returnClause.type, forKey: input) == nil else { return false }
            }
            guard values == 1, let result = node.signature.returnClause?.type else { return false }
            let fresh = Swift.Set(generics.filter { $0 != failure })
            return isRearranged(result, handlers: handlers, fresh: fresh) || isMapped(result, handlers: handlers, fresh: fresh)
                || isBound(result, handlers: handlers, fresh: fresh) || isFolded(result, handlers: handlers, fresh: fresh)
        }

        func isRearranged(_ result: TypeSyntax, handlers: [Swift.String: TypeSyntax], fresh: Swift.Set<Swift.String>) -> Swift.Bool {
            guard handlers.isEmpty, fresh.isEmpty, let arguments = arguments(of: result) else { return false }
            return arguments.count == parameters.count && Swift.Set(arguments) == Swift.Set(parameters)
        }

        func isMapped(_ result: TypeSyntax, handlers: [Swift.String: TypeSyntax], fresh: Swift.Set<Swift.String>) -> Swift.Bool {
            let mapped = handlers.mapValues(\.trimmedDescription)
            guard !mapped.isEmpty, Swift.Set(mapped.values) == fresh, fresh.count == mapped.count else { return false }
            return isWhole(result, of: parameters.map { mapped[$0] ?? $0 })
        }

        func isBound(_ result: TypeSyntax, handlers: [Swift.String: TypeSyntax], fresh: Swift.Set<Swift.String>) -> Swift.Bool {
            guard !handlers.isEmpty, let arguments = arguments(of: result), arguments.count == parameters.count,
                handlers.values.allSatisfy({ self.arguments(of: $0) == arguments })
            else { return false }
            var made: Swift.Set<Swift.String> = []
            for (parameter, argument) in zip(parameters, arguments) {
                if handlers[parameter] == nil {
                    guard argument == parameter else { return false }
                } else {
                    guard fresh.contains(argument), made.insert(argument).inserted else { return false }
                }
            }
            return made == fresh
        }

        func isFolded(_ result: TypeSyntax, handlers: [Swift.String: TypeSyntax], fresh: Swift.Set<Swift.String>) -> Swift.Bool {
            let output = result.trimmedDescription
            guard fresh == [output], !parameters.contains(output), handlers.count == parameters.count else { return false }
            return handlers.values.allSatisfy { $0.trimmedDescription == output }
        }

        func leaves(oneValue function: Compiler.Symbol) -> Swift.Bool {
            guard isUnconstrained, function.requirements.isEmpty, function.constraints.isEmpty,
                let node = Self.declaration(function.declaration, as: FunctionDeclSyntax.self),
                node.signature.effectSpecifiers?.throwsClause == nil, node.signature.parameterClause.parameters.count == 1,
                let parameter = node.signature.parameterClause.parameters.first, parameter.ellipsis == nil,
                let type = Self.bare(parameter.type)?.as(IdentifierTypeSyntax.self), type.name.text == name,
                let clause = type.genericArgumentClause, clause.arguments.count == parameters.count,
                let result = node.signature.returnClause?.type.trimmedDescription
            else { return false }
            let generics = node.genericParameterClause?.parameters.map(\.name.text) ?? []
            let left = clause.arguments.map(\.argument.trimmedDescription).filter { $0 != "Never" && $0 != "Swift.Never" }
            return left == [result] && generics == [result]
        }

        func gives(payload name: Swift.String, of member: Compiler.Symbol) -> Swift.Bool {
            guard let held = holds[name], parameters.contains(held), !member.requirements.contains(where: { $0.contains("==") }),
                let property = Self.declaration(member.declaration, as: VariableDeclSyntax.self), !Self.isStatic(property.modifiers),
                property.bindings.count == 1, let type = property.bindings.first?.typeAnnotation?.type.as(OptionalTypeSyntax.self)
            else { return false }
            return type.wrappedType.trimmedDescription == held
        }

        func gives(onlyValueOf member: Compiler.Symbol) -> Swift.Bool {
            let demanded = Swift.Set(member.requirements)
            let never = Swift.Set(parameters.filter { demanded.contains("\($0) == Never") || demanded.contains("\($0) == Swift.Never") })
            guard isUnconstrained, !never.isEmpty, never.count == member.requirements.count,
                Swift.Set(member.constraints).isSubset(of: member.requirements)
            else { return false }
            let left = parameters.filter { !never.contains($0) }
            guard left.count == 1, let only = left.first else { return false }
            if let property = Self.declaration(member.declaration, as: VariableDeclSyntax.self) {
                guard !Self.isStatic(property.modifiers), property.bindings.count == 1, let binding = property.bindings.first,
                    binding.accessorBlock?.tokens(viewMode: .sourceAccurate).contains(where: { $0.text == "set" }) != true
                else { return false }
                return binding.typeAnnotation?.type.trimmedDescription == only
            }
            guard let function = Self.declaration(member.declaration, as: FunctionDeclSyntax.self) else { return false }
            guard !Self.isStatic(function.modifiers), function.genericParameterClause == nil,
                function.signature.parameterClause.parameters.isEmpty, function.signature.effectSpecifiers?.throwsClause == nil
            else { return false }
            return function.signature.returnClause?.type.trimmedDescription == only
        }

        static func isStatic(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            modifiers.contains { $0.name.text == "static" || $0.name.text == "class" }
        }

        func isWhole(_ type: TypeSyntax, of arguments: [Swift.String]) -> Swift.Bool { self.arguments(of: type) == arguments }

        func arguments(of type: TypeSyntax) -> [Swift.String]? {
            guard let node = type.as(IdentifierTypeSyntax.self), node.name.text == name || node.name.text == "Self" else { return nil }
            guard let clause = node.genericArgumentClause else { return parameters }
            return clause.arguments.map(\.argument.trimmedDescription)
        }

        static func bare(_ type: TypeSyntax) -> TypeSyntax? {
            guard let node = type.as(AttributedTypeSyntax.self) else { return type }
            let isInout = node.specifiers.contains { $0.trimmedDescription == "inout" }
            return isInout ? nil : bare(node.baseType)
        }
    }
#endif
