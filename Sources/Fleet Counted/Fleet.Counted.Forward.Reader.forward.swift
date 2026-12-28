#if Command
    internal import Fleet
    import SwiftSyntax

    extension Fleet.Counted.Forward.Reader {
        static func forward(of node: FunctionDeclSyntax) -> Fleet.Counted.Forward? {
            guard let statements = node.body?.statements, statements.count == 1, let only = statements.first,
                let call = called(only.item), let receiver = receiver(of: call)
            else { return nil }
            let reader = Fleet.Counted.Forward.Reader(node.signature.parameterClause)
            reader.walk(call)
            return reader.isRead ? .init(receiver: receiver, parts: reader.parts(of: call)) : nil
        }

        static func called(_ item: CodeBlockItemSyntax.Item) -> ExprSyntax? {
            var expression = item.as(ReturnStmtSyntax.self)?.expression ?? item.as(ExprSyntax.self)
            if let sequence = expression?.as(SequenceExprSyntax.self), sequence.elements.count == 3,
                sequence.elements.first?.is(DiscardAssignmentExprSyntax.self) == true
            {
                expression = sequence.elements.last
            }
            if let attempt = expression?.as(TryExprSyntax.self), attempt.questionOrExclamationMark == nil { expression = attempt.expression }
            if let awaited = expression?.as(AwaitExprSyntax.self) { expression = awaited.expression }
            return expression
        }

        static func receiver(of call: ExprSyntax) -> Swift.String? {
            var rest = call
            var isCalled = false
            while true {
                if let function = rest.as(FunctionCallExprSyntax.self) {
                    isCalled = true
                    rest = function.calledExpression
                } else if let member = rest.as(MemberAccessExprSyntax.self), let base = member.base {
                    if let name = stored(member) { return isCalled ? name : nil }
                    rest = base
                } else {
                    return nil
                }
            }
        }

        static func stored(_ member: MemberAccessExprSyntax) -> Swift.String? {
            guard member.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) else { return nil }
            return plain(member.declName.baseName)
        }

        static func plain(_ token: TokenSyntax) -> Swift.String { token.text.filter { $0 != "`" } }

        func replace(_ node: some SyntaxProtocol, with part: Fleet.Counted.Forward.Part) {
            spoken.formUnion(node.tokens(viewMode: .sourceAccurate).map(\.id))
            if let first = node.firstToken(viewMode: .sourceAccurate) { given[first.id] = part }
        }

        func parts(of call: ExprSyntax) -> [Fleet.Counted.Forward.Part] {
            var parts: [Fleet.Counted.Forward.Part] = []
            var text = ""
            var isApart = false
            for token in call.tokens(viewMode: .sourceAccurate) {
                if isApart || !token.leadingTrivia.isEmpty, token.tokenKind != .period, !(parts.isEmpty && text.isEmpty) { text += " " }
                isApart = !token.trailingTrivia.isEmpty
                if let part = given[token.id] {
                    if !text.isEmpty { parts.append(.text(text)) }
                    text = ""
                    parts.append(part)
                } else if !spoken.contains(token.id) {
                    text += token.text
                }
            }
            return text.isEmpty ? parts : parts + [.text(text)]
        }
    }
#endif
