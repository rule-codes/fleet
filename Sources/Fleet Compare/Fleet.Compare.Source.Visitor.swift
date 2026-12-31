#if Command
    import Fleet
    import SwiftSyntax

    extension Fleet.Compare.Source {
        final class Visitor: SyntaxVisitor {
            let converter: SourceLocationConverter
            var owner: [Swift.String] = []
            var found: [Fleet.Compare.Declaration] = []
            var condition: [Swift.String] = []
            var exposed: [Swift.Bool] = []

            init(converter: SourceLocationConverter) {
                self.converter = converter
                super.init(viewMode: .sourceAccurate)
            }

            private func open(_ name: Swift.String) -> SyntaxVisitorContinueKind {
                owner.append(contentsOf: Self.path(name))
                exposed.append(false)
                return .visitChildren
            }

            private func close(_ name: Swift.String) {
                owner = Swift.Array(owner.dropLast(Self.path(name).count))
                _ = exposed.popLast()
            }

            static func path(_ name: Swift.String) -> [Swift.String] {
                var parts: [Swift.String] = []
                var part = ""
                var opened: [Swift.Character] = []
                var quoted = false
                for character in name {
                    switch character {
                    case "`": quoted = !quoted
                    case "<": opened.append(character)
                    case ">": _ = opened.popLast()

                    case "." where opened.isEmpty && !quoted:
                        parts.append(part)
                        part = ""

                    default:
                        if opened.isEmpty, !character.isWhitespace || quoted { part.append(character) }
                    }
                }
                return (parts + [part]).filter { !$0.isEmpty }
            }

            override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
                condition.append(node.condition?.trimmedDescription ?? "")
                return .visitChildren
            }

            override func visitPost(_: IfConfigClauseSyntax) {
                _ = condition.popLast()
            }

            override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { open(node.name.text) }
            override func visitPost(_ node: StructDeclSyntax) { close(node.name.text) }
            override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { open(node.name.text) }
            override func visitPost(_ node: ClassDeclSyntax) { close(node.name.text) }
            override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { open(node.name.text) }
            override func visitPost(_ node: EnumDeclSyntax) { close(node.name.text) }
            override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { open(node.name.text) }
            override func visitPost(_ node: ActorDeclSyntax) { close(node.name.text) }
            override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { open(node.name.text) }
            override func visitPost(_ node: ProtocolDeclSyntax) { close(node.name.text) }
            override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
                let kind = open(node.extendedType.trimmedDescription)
                _ = exposed.popLast()
                exposed.append(Self.isPublic(node.modifiers))
                return kind
            }
            override func visitPost(_ node: ExtensionDeclSyntax) { close(node.extendedType.trimmedDescription) }

            static func isPublic(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
                modifiers.contains { $0.detail == nil && ($0.name.tokenKind == .keyword(.public) || $0.name.text == "open") }
            }

            private func access(_ modifiers: DeclModifierListSyntax) -> (isPublic: Swift.Bool, isShared: Swift.Bool) {
                let stated = modifiers.contains { $0.detail == nil && ["private", "fileprivate", "internal", "package"].contains($0.name.text) }
                let isShared = modifiers.contains { ["static", "class"].contains($0.name.text) }
                return (Self.isPublic(modifiers) || (!stated && exposed.last == true), isShared)
            }

            static func unqualified(_ type: Swift.String) -> Swift.String {
                var kept = ""
                var name = ""
                var rest = type[...]
                while let character = rest.first {
                    if rest.hasPrefix("::") {
                        name = ""
                        rest = rest.dropFirst(2)
                        continue
                    }
                    if character.isLetter || character.isNumber || character == "_" {
                        name.append(character)
                    } else {
                        kept += name
                        kept.append(character)
                        name = ""
                    }
                    rest = rest.dropFirst()
                }
                return kept + name
            }

            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                add(
                    name: node.name.text,
                    parameters: node.signature.parameterClause.parameters,
                    result: node.signature.returnClause?.type.trimmedDescription ?? "",
                    kind: .function,
                    at: Syntax(node.name),
                    in: Syntax(node),
                    body: node.body.map { Syntax($0.statements) },
                    access: access(node.modifiers),
                    clauses: [
                        node.genericParameterClause?.trimmedDescription,
                        node.signature.effectSpecifiers?.trimmedDescription,
                        node.genericWhereClause?.trimmedDescription,
                    ]
                )
                return .skipChildren
            }

            override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
                add(
                    name: "init",
                    parameters: node.signature.parameterClause.parameters,
                    result: owner.joined(separator: "."),
                    kind: .initializer,
                    at: Syntax(node.initKeyword),
                    in: Syntax(node),
                    body: node.body.map { Syntax($0.statements) },
                    access: access(node.modifiers),
                    clauses: [
                        node.genericParameterClause?.trimmedDescription,
                        node.signature.effectSpecifiers?.trimmedDescription,
                        node.genericWhereClause?.trimmedDescription,
                    ]
                )
                return .skipChildren
            }

            override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
                for binding in node.bindings {
                    guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self), let block = binding.accessorBlock else {
                        continue
                    }
                    let body: Syntax? =
                        switch block.accessors {
                        case .getter(let statements): Syntax(statements)

                        case .accessors(let accessors):
                            accessors.first { $0.accessorSpecifier.tokenKind == .keyword(.get) }?.body
                                .map { Syntax($0.statements) }
                        }
                    add(
                        name: pattern.identifier.text,
                        parameters: [],
                        result: binding.typeAnnotation?.type.trimmedDescription ?? "",
                        kind: .property,
                        at: Syntax(pattern),
                        in: Syntax(node),
                        body: body,
                        access: access(node.modifiers),
                        clauses: []
                    )
                }
                return .skipChildren
            }

            private func add(
                name: Swift.String,
                parameters: FunctionParameterListSyntax,
                result: Swift.String,
                kind: Fleet.Compare.Declaration.Kind,
                at node: Syntax,
                in declaration: Syntax,
                body: Syntax?,
                access: (isPublic: Swift.Bool, isShared: Swift.Bool),
                clauses: [Swift.String?]
            ) {
                guard let body else { return }
                let length = body.trimmedDescription.split(whereSeparator: \.isNewline).count { line in
                    let text = line.drop(while: \.isWhitespace)
                    return !text.isEmpty && !text.hasPrefix("//")
                }
                let reading = Fleet.Compare.Source.Reading(viewMode: .sourceAccurate)
                reading.walk(body)
                found.append(
                    .init(
                        owner: owner,
                        name: name.filter { $0 != "`" },
                        labels: parameters.map { $0.firstName.text },
                        types: parameters.map { Self.unqualified($0.type.trimmedDescription) },
                        result: Self.unqualified(result),
                        kind: kind,
                        line: converter.location(for: node.positionAfterSkippingLeadingTrivia).line,
                        length: length,
                        references: reading.found,
                        body: .init(
                            words: Fleet.Compare.Source.Words.read(body, of: declaration, in: owner),
                            condition: condition,
                            signature: clauses.compactMap(\.self).map(Self.unqualified)
                        ),
                        isPublic: access.isPublic,
                        isShared: access.isShared
                    )
                )
            }
        }
    }
#endif
