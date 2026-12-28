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
                guard let module = node.path.first?.name.text else { return .skipChildren }
                let isExported = node.attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "_exported" }
                let access = node.modifiers.first?.name.text
                let reach: Reach = isExported ? .exported : access.map { $0 == "public" ? .shown : .hidden } ?? unmarked
                imports.append(.init(module: module, reach: reach))
                return .skipChildren
            }
        }
    }
#endif
