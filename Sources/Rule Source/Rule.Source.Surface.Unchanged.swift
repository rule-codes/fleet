#if Command
    internal import Rule
    internal import SwiftSyntax

    extension Rule.Source.Surface {
        struct Unchanged {
            private(set) var keys: Swift.Set<Swift.String> = []
        }
    }

    extension Rule.Source.Surface.Unchanged {
        init(of tree: Syntax) { read(tree) }

        private mutating func read(_ node: Syntax) {
            if let key = Self.key(of: node) { keys.insert(key) }
            guard node.is(SourceFileSyntax.self) || Self.group(node) != nil || Self.holds(node) else { return }
            for child in node.children(viewMode: .sourceAccurate) { read(child) }
        }

        static func passes(at position: AbsolutePosition, in tree: Syntax, upstream: Swift.Set<Swift.String>) -> Swift.Bool {
            guard let token = tree.token(at: position) else { return false }
            return sequence(first: Syntax(token), next: \.parent).contains { node in
                guard let key = Self.key(of: node), upstream.contains(key) else { return false }
                guard let group = Self.group(node) else { return true }
                return position < group.memberBlock.position && keeps(node, in: upstream)
            }
        }

        private static func keeps(_ node: Syntax, in upstream: Swift.Set<Swift.String>) -> Swift.Bool {
            guard let extended = node.as(ExtensionDeclSyntax.self), !extended.memberBlock.members.isEmpty else { return true }
            return !Self(of: Syntax(extended.memberBlock)).keys.isDisjoint(with: upstream)
        }

        private static func key(of node: Syntax) -> Swift.String? {
            if let group = Self.group(node) {
                let end = group.memberBlock.position
                return "\(place(of: node))\(text(of: node.tokens(viewMode: .sourceAccurate).prefix { $0.position < end }))"
            }
            let member = node.as(MemberBlockItemSyntax.self).map { Syntax($0.decl) }
            let item = member ?? node.as(CodeBlockItemSyntax.self).flatMap { isFileLevel(node) ? Syntax($0.item) : nil }
            guard let item, group(item) == nil, !item.is(IfConfigDeclSyntax.self), !item.is(ImportDeclSyntax.self) else { return nil }
            return "\(place(of: node))\(text(of: item.tokens(viewMode: .sourceAccurate)))"
        }

        private static func place(of node: Syntax) -> Swift.String {
            "\(Rule.Source.Surface.Conformances.owner(of: node) ?? "")|"
        }

        private static func text(of tokens: some Swift.Sequence<TokenSyntax>) -> Swift.String {
            tokens.map(\.text).filter { !$0.isEmpty }.joined(separator: " ")
        }

        private static func group(_ node: Syntax) -> (any DeclGroupSyntax)? { node.asProtocol((any DeclGroupSyntax).self) }

        private static func isFileLevel(_ node: Syntax) -> Swift.Bool {
            var outer = node.parent
            while let place = outer {
                if place.is(SourceFileSyntax.self) { return true }
                guard holds(place) else { return false }
                outer = place.parent
            }
            return false
        }

        private static func holds(_ node: Syntax) -> Swift.Bool {
            node.is(CodeBlockItemListSyntax.self) || node.is(CodeBlockItemSyntax.self) || node.is(MemberBlockSyntax.self)
                || node.is(MemberBlockItemListSyntax.self) || node.is(MemberBlockItemSyntax.self) || node.is(IfConfigDeclSyntax.self)
                || node.is(IfConfigClauseListSyntax.self) || node.is(IfConfigClauseSyntax.self)
        }
    }
#endif
