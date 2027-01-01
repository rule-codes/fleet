#if Command
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Rename
    internal import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Rename.Map {
        package func source(_ text: Swift.String) -> Swift.String {
            nested(retyped(text))
        }

        static func compact(_ text: Swift.String) -> Swift.String {
            Swift.String(text.filter { !$0.isWhitespace })
        }

        private func retyped(_ text: Swift.String) -> Swift.String {
            guard !types.isEmpty else { return text }
            return Self.edited(text) { node in
                let named =
                    node.is(IdentifierTypeSyntax.self) || node.is(MemberTypeSyntax.self)
                    || node.is(GenericSpecializationExprSyntax.self) || node.is(MemberAccessExprSyntax.self)
                guard named, let new = types[Self.compact(node.trimmedDescription)] else { return nil }
                return new
            }
        }

        private func nested(_ text: Swift.String) -> Swift.String {
            guard !nests.isEmpty else { return text }
            return Self.edited(text) { node in
                guard let call = node.as(FunctionCallExprSyntax.self), let nest = nest(for: call) else { return nil }
                return Self.written(call, as: nest)
            }
        }

        private static func edited(_ text: Swift.String, replacement: (Syntax) -> Swift.String?) -> Swift.String {
            var edits: [Source::Source.Swift.Rename.Edit] = []
            func visit(_ node: Syntax) {
                if let new = replacement(node) {
                    edits.append(.init(replacing: node, with: new))
                    return
                }
                for child in node.children(viewMode: .sourceAccurate) { visit(child) }
            }
            visit(Syntax(Parser.parse(source: text)))
            return Source::Source.Swift.Rename.Edit.applied(edits, to: text)
        }

        private func nest(for call: FunctionCallExprSyntax) -> Fleet.Rename.Map.Nest? {
            var called = Self.compact(call.calledExpression.trimmedDescription)
            if called.hasSuffix(".init") { called = Swift.String(called.dropLast(5)) }
            guard called == "Self" else { return nests[called] }
            var node = call.parent
            while let current = node {
                if let extended = current.as(ExtensionDeclSyntax.self) {
                    return nests[Self.compact(extended.extendedType.trimmedDescription)]
                }
                if current.asProtocol((any DeclGroupSyntax).self) != nil { return nil }
                node = current.parent
            }
            return nil
        }

        private static func deeper(_ argument: Swift.String) -> Swift.String {
            argument.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
                .map { $0.offset == 0 || $0.element.isEmpty ? Swift.String($0.element) : "    " + $0.element }
                .joined(separator: "\n")
        }

        private static func trimmed(_ text: Swift.String) -> Swift.String {
            Swift.String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        }

        private static func written(_ call: FunctionCallExprSyntax, as nest: Fleet.Rename.Map.Nest) -> Swift.String? {
            guard let close = call.rightParen, call.trailingClosure == nil, let first = call.arguments.first else { return nil }
            if let inner = first.expression.as(FunctionCallExprSyntax.self), compact(inner.calledExpression.trimmedDescription) == nest.call {
                return nil
            }
            let arguments = Swift.Array(call.arguments)
            let labelled = Swift.Dictionary(arguments.map { ($0.label?.text ?? "_", $0) }, uniquingKeysWith: { first, _ in first })
            let moved = nest.labels.compactMap { labelled[$0] }
            guard !moved.isEmpty else { return nil }
            let taken = Swift.Set(moved.map(\.id))
            let kept = arguments.filter { !taken.contains($0.id) }
            func bare(_ argument: LabeledExprSyntax) -> Swift.String {
                argument.with(\.trailingComma, nil).description
            }
            let leading = first.leadingTrivia.description
            let called = call.calledExpression.trimmedDescription
            guard let newline = leading.lastIndex(of: "\n") else {
                let inner = "\(nest.call)(\(moved.map { trimmed(bare($0)) }.joined(separator: ", ")))"
                return "\(called)(\(([inner] + kept.map { trimmed(bare($0)) }).joined(separator: ", ")))"
            }
            let indent = Swift.String(leading[leading.index(after: newline)...])
            let nestedCall = "\n\(indent)\(nest.call)(\(moved.map { Self.deeper(bare($0)) }.joined(separator: ","))\n\(indent))"
            let all = [nestedCall] + kept.map(bare)
            return "\(called)(\(all.joined(separator: ","))\(close.leadingTrivia.description))"
        }
    }
#endif
