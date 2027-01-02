#if Command
    internal import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Laws.Visitor {
        static func read(_ source: Fleet.Laws.Source, isSupport: Swift.Bool) -> Fleet.Laws.Visitor {
            let tree = Parser.parse(source: source.text)
            let visitor = Fleet.Laws.Visitor(file: source.file, isSupport: isSupport, tree: tree)
            visitor.walk(tree)
            return visitor
        }

        var path: [Swift.String] { scopes.flatMap(\.path) }

        func open(
            _ name: TokenSyntax,
            _ parameters: GenericParameterClauseSyntax?,
            _ clause: GenericWhereClauseSyntax?,
            _ attributes: AttributeListSyntax
        ) -> SyntaxVisitorContinueKind {
            let own = path + [Self.plain(name)]
            let isAnswered = Self.has("Interface", attributes)
            let answered: [Fleet.Laws.Reference] = isAnswered ? [.init(path: ["Interface"], scope: own)] : []
            declared.append(own)
            bounds.append((own, Self.references(in: parameters, scope: own) + Self.references(in: clause, scope: own) + answered))
            scopes.append(.init(text: name.text, path: [Self.plain(name)], references: [], isPublic: false, isHidden: Self.isHidden(attributes), isAnswered: isAnswered))
            return .visitChildren
        }

        func requirements(of node: ProtocolDeclSyntax, at path: [Swift.String]) -> [Fleet.Laws.Reference] {
            node.memberBlock.members.compactMap { $0.decl.as(VariableDeclSyntax.self) }
                .flatMap(\.bindings)
                .flatMap { Self.references(in: $0.typeAnnotation, scope: path) }
        }

        func refinements(of node: ProtocolDeclSyntax, scope: [Swift.String]) -> [Fleet.Laws.Reference] {
            let inherited = node.inheritanceClause?.inheritedTypes.map(\.type) ?? []
            let constrained = (node.genericWhereClause?.requirements ?? []).compactMap { requirement -> TypeSyntax? in
                guard let conformance = requirement.requirement.as(ConformanceRequirementSyntax.self), conformance.leftType.trimmedDescription == "Self" else { return nil }
                return conformance.rightType
            }
            return (inherited + constrained).flatMap(Self.refined).map { .init(path: $0, scope: scope) }
        }

        static func refined(_ type: TypeSyntax) -> [[Swift.String]] {
            if type.is(SuppressedTypeSyntax.self) { return [] }
            if let composition = type.as(CompositionTypeSyntax.self) { return composition.elements.flatMap { refined($0.type) } }
            if let attributed = type.as(AttributedTypeSyntax.self) { return refined(attributed.baseType) }
            return [path(of: type) ?? [type.trimmedDescription]]
        }

        static func isRequiring(_ members: MemberBlockItemListSyntax) -> Swift.Bool {
            members.contains { member in
                if member.decl.is(AssociatedTypeDeclSyntax.self) || member.decl.is(TypeAliasDeclSyntax.self) { return false }
                guard let conditional = member.decl.as(IfConfigDeclSyntax.self) else { return true }
                return conditional.clauses.contains { clause in
                    guard case .decls(let nested) = clause.elements else { return false }
                    return isRequiring(nested)
                }
            }
        }

        func line(of node: Syntax) -> Swift.Int {
            converter.location(for: node.positionAfterSkippingLeadingTrivia).line
        }

        func isShown(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            Self.isPublic(modifiers) || modifiers.isEmpty && scopes.last?.isPublic == true
        }

        static func isPublic(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            modifiers.contains { $0.name.tokenKind == .keyword(.public) }
        }

        static func isHidden(_ attributes: AttributeListSyntax) -> Swift.Bool { has("_spi", attributes) }

        static func has(_ name: Swift.String, _ attributes: AttributeListSyntax) -> Swift.Bool {
            attributes.contains { $0.as(AttributeSyntax.self).flatMap { path(of: $0.attributeName) }?.last == name }
        }

        static func plain(_ token: TokenSyntax) -> Swift.String { token.text.filter { $0 != "`" } }

        static func path(of type: TypeSyntax) -> [Swift.String]? {
            if let named = type.as(IdentifierTypeSyntax.self) { return [plain(named.name)] }
            guard let member = type.as(MemberTypeSyntax.self), let base = path(of: member.baseType) else { return nil }
            return base + [plain(member.name)]
        }

        static func references(in node: (some SyntaxProtocol)?, scope: [Swift.String]) -> [Fleet.Laws.Reference] {
            guard let node else { return [] }
            let types = Types(viewMode: .sourceAccurate)
            types.walk(node)
            return types.paths.map { .init(path: $0, scope: scope) }
        }
    }
#endif
