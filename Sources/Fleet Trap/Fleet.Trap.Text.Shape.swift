#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Trap.Text {
        struct Shape {
            let text: Swift.String
            let words: Swift.Set<Swift.String>
            let inherits: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Trap.Text.Shape {
        init?(_ node: Syntax) {
            guard let parts = Self.parts(of: node) else { return nil }
            self.init(text: parts.map(\.trimmedDescription).joined(separator: " "), words: Self.words(parts), inherits: Self.inherits(node))
        }

        static func words(_ nodes: [Syntax]) -> Swift.Set<Swift.String> {
            nodes.flatMap { $0.tokens(viewMode: .sourceAccurate) }.reduce(into: []) { words, token in
                if case .identifier(let name) = token.tokenKind { words.insert(name.filter { $0 != "`" }) }
            }
        }

        private static func inherits(_ node: Syntax) -> Swift.Set<Swift.String> {
            let clause = node.asProtocol((any DeclGroupSyntax).self)?.inheritanceClause
            return .init(clause?.inheritedTypes.flatMap { names(of: $0.type) } ?? [])
        }

        static func names(of type: TypeSyntax) -> [Swift.String] {
            switch type.as(TypeSyntaxEnum.self) {
            case .identifierType(let it): [it.name.text.filter { $0 != "`" }]
            case .memberType(let it): [it.name.text.filter { $0 != "`" }]
            case .attributedType(let it): names(of: it.baseType)
            case .compositionType(let it): it.elements.flatMap { names(of: $0.type) }
            default: []
            }
        }

        private static func parts(of node: Syntax) -> [Syntax]? {
            if let alias = node.as(TypeAliasDeclSyntax.self) { return [Syntax(alias)] }
            guard let group = node.asProtocol((any DeclGroupSyntax).self) else { return nil }
            let head = Swift.Set([Syntax(group.memberBlock).id])
            let inside = group.memberBlock.members.map(\.decl).filter { $0.is(EnumCaseDeclSyntax.self) || $0.is(AssociatedTypeDeclSyntax.self) }
            return node.children(viewMode: .sourceAccurate).filter { !head.contains($0.id) } + inside.map { Syntax($0) }
        }
    }
#endif
