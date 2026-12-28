#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Trap.Text {
        struct Shape {
            let text: Swift.String
            let words: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Trap.Text.Shape {
        init?(_ node: Syntax) {
            guard let parts = Self.parts(of: node) else { return nil }
            self.init(text: parts.map(\.trimmedDescription).joined(separator: " "), words: Self.words(parts))
        }

        static func words(_ nodes: [Syntax]) -> Swift.Set<Swift.String> {
            nodes.flatMap { $0.tokens(viewMode: .sourceAccurate) }.reduce(into: []) { words, token in
                if case .identifier(let name) = token.tokenKind { words.insert(name.filter { $0 != "`" }) }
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
