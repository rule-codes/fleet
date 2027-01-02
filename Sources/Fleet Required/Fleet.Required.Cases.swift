#if Command
    import Compiler
    import Compiler_Symbol
    import Fleet
    import SwiftSyntax

    extension Fleet.Required {
        struct Cases {
            let generics: Swift.Set<Swift.String>
            let holds: [Swift.String: [TypeSyntax]]
            let aliases: [[Swift.String]]
        }
    }

    extension Fleet.Required.Cases {
        init?(generics: Swift.Set<Swift.String>, cases: [Compiler.Symbol], aliases: [[Swift.String]]) {
            var holds: [Swift.String: [TypeSyntax]] = [:]
            for entry in cases {
                let member = Fleet.Required.Forced.declaration("enum E { \(entry.declaration) }", as: EnumDeclSyntax.self)?.memberBlock.members.first
                guard let element = member?.decl.as(EnumCaseDeclSyntax.self)?.elements.first else { return nil }
                let name = element.name.text.filter { $0 != "`" }
                let held: [TypeSyntax] = element.parameterClause?.parameters.map(\.type) ?? []
                guard holds.updateValue(held, forKey: name) == nil else { return nil }
            }
            self.init(generics: generics, holds: holds, aliases: aliases)
        }

        func reads(_ branches: [Fleet.Required.Reading.Branch], as type: TypeSyntax) -> Swift.Bool {
            let wanted = Self.unwrapped(type)
            var taken: [Swift.String: Swift.Int] = [:]
            var named: Swift.Set<Swift.String> = []
            for branch in branches {
                guard named.insert(branch.name).inserted, let held = holds[branch.name] else { return false }
                if let position = branch.position {
                    guard held.count == branch.count, held.indices.contains(position), mayMatch(held[position], wanted) else { return false }
                    taken[branch.name] = position
                }
            }
            return holds.allSatisfy { name, held in
                held.indices.allSatisfy { index in index == taken[name] || isDistinct(held[index], wanted) }
            }
        }

        func wraps(_ type: TypeSyntax, in name: Swift.String) -> Swift.Bool {
            guard generics.isEmpty, let held = holds[name], held.count == 1, let payload = held.first, mayMatch(payload, type),
                Self.nominal(Self.unwrapped(payload)) != nil, Self.nominal(Self.unwrapped(type)) != nil
            else { return false }
            let wanted = Self.unwrapped(type)
            return holds.allSatisfy { other, held in other == name || held.allSatisfy { isDistinct($0, wanted) } }
        }

        func isDistinct(_ held: TypeSyntax, _ wanted: TypeSyntax) -> Swift.Bool {
            let held = Self.unwrapped(held)
            return isGeneric(held) == isGeneric(wanted) && !mayMatch(held, wanted)
        }

        func isGeneric(_ type: TypeSyntax) -> Swift.Bool {
            type.as(IdentifierTypeSyntax.self).map { $0.genericArgumentClause == nil && generics.contains($0.name.text) } ?? false
        }

        func mayMatch(_ held: TypeSyntax, _ wanted: TypeSyntax) -> Swift.Bool {
            let held = Self.unwrapped(held)
            if held.trimmedDescription == wanted.trimmedDescription { return true }
            guard let first = Self.nominal(held), let second = Self.nominal(wanted) else { return true }
            if aliases.contains(where: { Self.isSuffix($0, first.path) || Self.isSuffix($0, second.path) }) { return true }
            guard Self.isSuffix(first.path, second.path) else { return false }
            guard first.arguments.count == second.arguments.count else { return first.arguments.isEmpty || second.arguments.isEmpty }
            return zip(first.arguments, second.arguments).allSatisfy { mayMatch($0, $1) }
        }

        static func isSuffix(_ first: [Swift.String], _ second: [Swift.String]) -> Swift.Bool {
            first.reversed().starts(with: second.reversed()) || second.reversed().starts(with: first.reversed())
        }

        static func unwrapped(_ type: TypeSyntax) -> TypeSyntax {
            if let node = type.as(OptionalTypeSyntax.self) { return unwrapped(node.wrappedType) }
            if let node = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) { return unwrapped(node.wrappedType) }
            if let node = type.as(AttributedTypeSyntax.self) { return unwrapped(node.baseType) }
            return type
        }

        static func nominal(_ type: TypeSyntax) -> (path: [Swift.String], arguments: [TypeSyntax])? {
            if let node = type.as(ArrayTypeSyntax.self) { return (["Array"], [node.element]) }
            if let node = type.as(DictionaryTypeSyntax.self) { return (["Dictionary"], [node.key, node.value]) }
            let name: TokenSyntax
            let clause: GenericArgumentClauseSyntax?
            var path: [Swift.String] = []
            if let node = type.as(IdentifierTypeSyntax.self) {
                (name, clause) = (node.name, node.genericArgumentClause)
            } else if let node = type.as(MemberTypeSyntax.self), let base = nominal(node.baseType) {
                (name, clause, path) = (node.name, node.genericArgumentClause, base.path)
            } else {
                return nil
            }
            path.append(name.text.filter { $0 != "`" })
            if path.count > 1, path.first == "Swift" { path.removeFirst() }
            let arguments = clause?.arguments.compactMap { $0.argument.as(TypeSyntax.self) } ?? []
            return (path, arguments)
        }
    }
#endif
