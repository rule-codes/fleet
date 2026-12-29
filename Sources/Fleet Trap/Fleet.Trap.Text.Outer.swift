#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Trap.Text {
        struct Outer {
            let range: Swift.Range<Swift.Int>
            let name: Swift.String?
            let header: Swift.String
            let text: Swift.String
            let words: Swift.Set<Swift.String>
            let shape: Fleet.Trap.Text.Shape?
        }
    }

    extension Fleet.Trap.Text.Outer {
        static func all(in node: Syntax) -> [Self] {
            var found = header(of: node).map { [Self(node, $0.compactMap(\.self))] } ?? []
            if node.is(CodeBlockSyntax.self) || node.is(AccessorBlockSyntax.self) { return found }
            for child in node.children(viewMode: .sourceAccurate) { found += all(in: child) }
            return found
        }

        private init(_ node: Syntax, _ header: [Syntax]) {
            let start = node.positionAfterSkippingLeadingTrivia.utf8Offset
            self.init(
                range: start..<Swift.max(start, node.endPositionBeforeTrailingTrivia.utf8Offset),
                name: Self.name(of: node),
                header: header.map(\.trimmedDescription).joined(separator: " "),
                text: node.trimmedDescription,
                words: Fleet.Trap.Text.Shape.words(header),
                shape: Fleet.Trap.Text.Shape(node)
            )
        }

        private static func name(of node: Syntax) -> Swift.String? {
            if let extended = node.as(ExtensionDeclSyntax.self)?.extendedType { return Fleet.Trap.Text.Shape.names(of: extended).first }
            return node.asProtocol((any NamedDeclSyntax).self)?.name.text.filter { $0 != "`" }
        }

        private static func header(of node: Syntax) -> [Syntax?]? {
            let parts: [Syntax?]
            switch node.as(SyntaxEnum.self) {
            case .extensionDecl(let it): parts = [Syntax(it.extensionKeyword), Syntax(it.extendedType), Syntax(it.genericWhereClause)]
            case .structDecl(let it): parts = [Syntax(it.structKeyword), Syntax(it.name), Syntax(it.genericParameterClause), Syntax(it.genericWhereClause)]
            case .enumDecl(let it): parts = [Syntax(it.enumKeyword), Syntax(it.name), Syntax(it.genericParameterClause), Syntax(it.genericWhereClause)]
            case .classDecl(let it): parts = [Syntax(it.classKeyword), Syntax(it.name), Syntax(it.genericParameterClause), Syntax(it.genericWhereClause)]
            case .actorDecl(let it): parts = [Syntax(it.actorKeyword), Syntax(it.name), Syntax(it.genericParameterClause), Syntax(it.genericWhereClause)]
            case .protocolDecl(let it): parts = [Syntax(it.protocolKeyword), Syntax(it.name), Syntax(it.genericWhereClause)]
            case .subscriptDecl(let it): parts = [Syntax(it.with(\.accessorBlock, nil))]
            case .variableDecl(let it) where it.bindings.count > 1: parts = [Syntax(it.bindingSpecifier)]
            case .variableDecl(let it): parts = [Syntax(it.with(\.bindings, .init(it.bindings.map { $0.with(\.accessorBlock, nil) })))]
            case .typeAliasDecl(let it): parts = [Syntax(it.typealiasKeyword), Syntax(it.name)]
            default: return nil
            }
            return parts
        }
    }
#endif
