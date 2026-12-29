#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Composition.Imported {
        final class Visitor: SyntaxVisitor {
            let unmarked: Reach
            var imports: [Fleet.Composition.Imported] = []

            init(unmarked: Reach) {
                self.unmarked = unmarked
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

            override func visit(_ node: MemberBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

            override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
                let isExported = node.attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "_exported" }
                let access = node.modifiers.first?.name.text
                let reach: Reach = isExported ? .exported : access.map { $0 == "public" ? .shown : .hidden } ?? unmarked
                imports += node.path.prefix(1).map { .init(module: $0.name.text, reach: reach) }
                return .skipChildren
            }
        }
    }
#endif
