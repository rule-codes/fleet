#if Command
    import Fleet
    import SwiftSyntax

    extension Fleet.Compare.Requirements {
        final class Visitor: SyntaxVisitor {
            var members: [Swift.String: Swift.Set<Swift.String>] = [:]
            var inherited: [Swift.String: Swift.Set<Swift.String>] = [:]

            private func conform(_ name: Swift.String, to clause: InheritanceClauseSyntax?) {
                guard let clause, let own = Fleet.Compare.Source.Visitor.path(name).last else { return }
                let named = clause.inheritedTypes.compactMap { Fleet.Compare.Source.Visitor.path($0.type.trimmedDescription).last }
                inherited[own, default: []].formUnion(named)
            }

            override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
                conform(node.name.text, to: node.inheritanceClause)
                return .visitChildren
            }

            override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
                conform(node.name.text, to: node.inheritanceClause)
                return .visitChildren
            }

            override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
                conform(node.name.text, to: node.inheritanceClause)
                return .visitChildren
            }

            override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
                conform(node.name.text, to: node.inheritanceClause)
                return .visitChildren
            }

            override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
                conform(node.extendedType.trimmedDescription, to: node.inheritanceClause)
                return .visitChildren
            }

            override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
                conform(node.name.text, to: node.inheritanceClause)
                let written = node.memberBlock.members.flatMap { member -> [Swift.String] in
                    if let function = member.decl.as(FunctionDeclSyntax.self) { return [function.name.text] }
                    if member.decl.is(InitializerDeclSyntax.self) { return ["init"] }
                    return member.decl.as(VariableDeclSyntax.self)?.bindings.compactMap {
                        $0.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
                    } ?? []
                }
                members[node.name.text, default: []].formUnion(written)
                return .visitChildren
            }
        }
    }
#endif
