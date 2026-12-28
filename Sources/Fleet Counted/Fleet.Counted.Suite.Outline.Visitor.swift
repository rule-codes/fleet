#if Command
    internal import Fleet
    import SwiftSyntax

    extension Fleet.Counted.Suite.Outline {
        final class Visitor: SyntaxVisitor {
            var members: [Swift.String] = []

            override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
                guard node.name.text == Fleet.Counted.Suite.name else { return .skipChildren }
                for member in node.memberBlock.members {
                    if let function = member.decl.as(FunctionDeclSyntax.self), Self.isShared(function.modifiers) {
                        members.append("static func \(function.name.text)\(function.signature.trimmedDescription) { fatalError() }")
                    } else if let alias = member.decl.as(TypeAliasDeclSyntax.self), Self.isShared(alias.modifiers) {
                        members.append("typealias \(alias.name.text) \(alias.initializer.trimmedDescription)")
                    }
                }
                return .skipChildren
            }

            override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

            private static func isShared(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
                !modifiers.contains { ["private", "fileprivate"].contains($0.name.text) }
            }
        }
    }
#endif
