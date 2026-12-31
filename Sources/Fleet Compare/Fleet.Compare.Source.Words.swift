#if Command
    import Fleet
    import SwiftSyntax

    extension Fleet.Compare.Source {
        final class Words: SyntaxVisitor {
            var bound: Swift.Set<Swift.String> = []

            private func bind(_ token: TokenSyntax) {
                bound.insert(token.text)
            }

            override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
                if let condition = node.parent?.as(OptionalBindingConditionSyntax.self), condition.initializer == nil { return .skipChildren }
                bind(node.identifier)
                return .skipChildren
            }

            override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
                bind(node.secondName ?? node.firstName)
                return .visitChildren
            }

            override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
                bind(node.secondName ?? node.firstName)
                return .visitChildren
            }

            override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
                bind(node.name)
                return .visitChildren
            }

            override func visit(_ node: GenericParameterSyntax) -> SyntaxVisitorContinueKind {
                bind(node.name)
                return .visitChildren
            }

            static func read(_ body: Syntax, of declaration: Syntax, in owner: [Swift.String]) -> [Swift.String] {
                let visitor = Fleet.Compare.Source.Words(viewMode: .sourceAccurate)
                visitor.walk(declaration)
                let own = Swift.Set(owner)
                var order: [Swift.String: Swift.Int] = [:]
                var words: [Swift.String] = []
                var previous: TokenKind = .endOfFile
                for token in body.tokens(viewMode: .sourceAccurate) {
                    defer { previous = token.tokenKind }
                    let text = token.text
                    if token.nextToken(viewMode: .sourceAccurate)?.text == "::" || text == "::" { continue }
                    guard case .identifier = token.tokenKind, previous != .period, token.previousToken(viewMode: .sourceAccurate)?.text != "." else {
                        words.append(text)
                        continue
                    }
                    let isLabel = token.parent?.as(LabeledExprSyntax.self)?.label?.id == token.id
                    if !isLabel, visitor.bound.contains(text) {
                        let index = order[text] ?? order.count
                        order[text] = index
                        words.append("=\(index)")
                    } else {
                        words.append(own.contains(text) ? "Self" : text)
                    }
                }
                return words
            }
        }
    }
#endif
