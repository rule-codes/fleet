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
        }
    }

    extension Fleet.Required.Forced {
        init?(_ type: Compiler.Symbol, cases: [Compiler.Symbol]) {
            guard type.kind == "enum", let name = type.components.last,
                let clause = Self.declaration(type.declaration, as: EnumDeclSyntax.self)?.genericParameterClause
            else { return nil }
            let parameters = clause.parameters.map(\.name.text)
            var held: [Swift.String] = []
            held.reserveCapacity(cases.count)
            for entry in cases {
                let member = Self.declaration("enum E { \(entry.declaration) }", as: EnumDeclSyntax.self)?.memberBlock.members.first
                guard let values = member?.decl.as(EnumCaseDeclSyntax.self)?.elements.first?.parameterClause?.parameters, values.count == 1,
                    let value = values.first
                else { return nil }
                held.append(value.type.trimmedDescription)
            }
            guard held.count == parameters.count, Swift.Set(held) == Swift.Set(parameters) else { return nil }
            self.init(name: name, parameters: parameters, isUnconstrained: type.constraints.isEmpty)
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
            var mapped: [Swift.String: Swift.String] = [:]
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
                let output = closure.returnClause.type.trimmedDescription
                guard generics.contains(output), output != failure, !mapped.values.contains(output), mapped.updateValue(output, forKey: input) == nil else {
                    return false
                }
            }
            guard values == 1, generics.allSatisfy({ $0 == failure || mapped.values.contains($0) }), let result = node.signature.returnClause?.type else {
                return false
            }
            return isWhole(result, of: parameters.map { mapped[$0] ?? $0 })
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

        func isWhole(_ type: TypeSyntax, of arguments: [Swift.String]) -> Swift.Bool {
            guard let node = type.as(IdentifierTypeSyntax.self), node.name.text == name || node.name.text == "Self" else { return false }
            guard let clause = node.genericArgumentClause else { return arguments == parameters }
            return clause.arguments.map(\.argument.trimmedDescription) == arguments
        }

        static func bare(_ type: TypeSyntax) -> TypeSyntax? {
            guard let node = type.as(AttributedTypeSyntax.self) else { return type }
            let isInout = node.specifiers.contains { $0.trimmedDescription == "inout" }
            return isInout ? nil : bare(node.baseType)
        }
    }
#endif
