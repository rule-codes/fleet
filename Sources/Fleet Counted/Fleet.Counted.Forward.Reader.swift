#if Command
    internal import Fleet
    import SwiftSyntax

    extension Fleet.Counted.Forward {
        final class Reader: SyntaxVisitor {
            let parameters: [Swift.String: Fleet.Counted.Forward.Part]
            var given: [SyntaxIdentifier: Fleet.Counted.Forward.Part] = [:]
            var spoken: Swift.Set<SyntaxIdentifier> = []
            var isRead = true

            init(_ clause: FunctionParameterClauseSyntax) {
                let named = clause.parameters.enumerated().map { place, parameter in
                    let name = Self.plain(parameter.secondName ?? parameter.firstName)
                    return (name, Fleet.Counted.Forward.Part.parameter(place, fallback: parameter.defaultValue?.value.trimmedDescription))
                }
                self.parameters = Swift.Dictionary(named) { first, _ in first }
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
                guard let name = Self.stored(node) else { return .visitChildren }
                replace(node, with: .stored(name))
                return .skipChildren
            }

            override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
                if node.parent?.as(MemberAccessExprSyntax.self)?.declName.id == node.id { return .skipChildren }
                let name = Self.plain(node.baseName)
                if let parameter = parameters[name] {
                    replace(node, with: parameter)
                } else if name.first?.isUppercase != true || name == "Self" {
                    isRead = false
                }
                return .skipChildren
            }

            override func visit(_: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
                isRead = false
                return .skipChildren
            }
        }
    }
#endif
