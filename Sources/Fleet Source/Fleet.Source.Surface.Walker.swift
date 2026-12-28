#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Source.Surface {
        struct Walker {
            var declarations: [Fleet.Source.Surface.Declaration] = []
            var imports: [Fleet.Source.Surface.Import] = []
            var requirements: [Swift.String] = []
            var every = false
        }
    }

    extension Fleet.Source.Surface.Walker {
        mutating func walk(_ items: CodeBlockItemListSyntax, in scope: Fleet.Source.Surface.Scope) {
            for item in items {
                if let decl = item.item.as(DeclSyntax.self) { visit(decl, in: scope) }
            }
        }

        mutating func walk(_ items: MemberBlockItemListSyntax, in scope: Fleet.Source.Surface.Scope) {
            for item in items { visit(item.decl, in: scope) }
        }

        mutating func visit(_ decl: DeclSyntax, in scope: Fleet.Source.Surface.Scope) {
            if let conditional = decl.as(IfConfigDeclSyntax.self) {
                for clause in conditional.clauses {
                    if case .statements(let items) = clause.elements { walk(items, in: scope) }
                    if case .decls(let items) = clause.elements { walk(items, in: scope) }
                }
                return
            }
            if let imported = decl.as(ImportDeclSyntax.self) {
                keep(imported)
                return
            }
            if let extended = decl.as(ExtensionDeclSyntax.self) {
                walk(extended, in: scope)
                return
            }
            guard every || Self.visible(decl, in: scope) else { return }
            keep(decl, in: scope)
            if let required = decl.as(ProtocolDeclSyntax.self) { keep(requirementsOf: required) }
            guard let group = decl.asProtocol((any DeclGroupSyntax).self), let named = decl.asProtocol((any NamedDeclSyntax).self)
            else { return }
            let inner = Fleet.Source.Surface.Scope(
                name: Self.qualified(named.name.text, in: scope),
                visible: true,
                exported: decl.is(ProtocolDeclSyntax.self)
            )
            walk(group.memberBlock.members, in: inner)
        }

        private mutating func walk(_ extended: ExtensionDeclSyntax, in scope: Fleet.Source.Surface.Scope) {
            let type = Self.normalized(extended.extendedType)
            let names = extended.modifiers.map(\.name.text)
            let exported = names.contains("public") || names.contains("open")
            let hidden = names.contains(where: ["internal", "fileprivate", "private", "package"].contains)
            let renames = Self.renames(of: DeclSyntax(extended))
            let header = [Syntax(extended.extendedType)] + [extended.genericWhereClause.map(Syntax.init)].compactMap { $0 }
            if let inheritance = extended.inheritanceClause, !hidden {
                let parts = [Syntax(inheritance)] + header
                for inherited in inheritance.inheritedTypes {
                    let key = "\(type)|conformance \(Self.normalized(inherited.type))"
                    declarations.append(.init(key: key, parts: parts, renames: renames))
                }
            }
            let first = declarations.count
            walk(extended.memberBlock.members, in: .init(name: type, visible: !hidden, exported: exported))
            for member in declarations.dropFirst(first) where member.key.hasPrefix("\(type)|") {
                declarations.append(.init(key: member.key, parts: header, renames: []))
            }
        }

        private mutating func keep(requirementsOf required: ProtocolDeclSyntax) {
            for member in required.memberBlock.members {
                requirements += Self.shapes(of: member.decl).map { "\(required.name.text)|\($0.text)" }
            }
        }

        private mutating func keep(_ imported: ImportDeclSyntax) {
            imports += imported.path.prefix(1).map { .init(module: $0.name.text, node: Syntax(imported)) }
        }

        private mutating func keep(_ decl: DeclSyntax, in scope: Fleet.Source.Surface.Scope) {
            let renames = Self.renames(of: decl)
            for shape in Self.shapes(of: decl) {
                let text = Self.relative(shape.text, to: scope.name)
                declarations.append(.init(key: "\(scope.name)|\(text)", parts: shape.parts, renames: renames))
            }
        }
    }

    extension Fleet.Source.Surface.Walker {
        static let modules: Swift.Set<Swift.String> = ["Swift", "Foundation"]

        static func visible(_ decl: DeclSyntax, in scope: Fleet.Source.Surface.Scope) -> Swift.Bool {
            guard scope.visible else { return false }
            if decl.is(EnumCaseDeclSyntax.self) { return true }
            let modifiers = decl.asProtocol((any WithModifiersSyntax).self)?.modifiers.filter { $0.detail == nil } ?? []
            let names = modifiers.map(\.name.text)
            if names.contains("public") || names.contains("open") { return true }
            if names.contains(where: ["internal", "fileprivate", "private", "package"].contains) { return false }
            return scope.exported
        }

        static func renames(of decl: DeclSyntax) -> [Syntax] {
            let attributes = decl.asProtocol((any WithAttributesSyntax).self)?.attributes ?? []
            return attributes.compactMap { element in
                guard let attribute = element.as(AttributeSyntax.self),
                    attribute.attributeName.trimmedDescription == "available",
                    case .availability(let arguments)? = attribute.arguments
                else { return nil }
                var deprecated = false
                var renamed = false
                var rewrite = false
                for argument in arguments {
                    switch argument.argument {
                    case .token(let token):
                        if token.text == "deprecated" { deprecated = true }

                    case .availabilityLabeledArgument(let labeled):
                        if labeled.label.text == "renamed" { renamed = true }
                        if labeled.label.text == "message" {
                            rewrite = labeled.value.trimmedDescription.hasPrefix("\"rewrite: ")
                        }

                    default:
                        break
                    }
                }
                return deprecated && renamed && !rewrite ? Syntax(attribute) : nil
            }
        }

        static func relative(_ shape: Swift.String, to type: Swift.String) -> Swift.String {
            var spellings: [Swift.String] = []
            var outer: [Swift.String] = []
            var prefix = ""
            var components = Swift.ArraySlice(type.split(separator: "."))
            while let first = components.first {
                spellings.append(components.joined(separator: "."))
                if !prefix.isEmpty { outer.insert(prefix, at: 0) }
                prefix += "\(first)."
                components = components.dropFirst()
            }
            var text = ""
            var word = ""
            func close() {
                if let spelling = spellings.first(where: { word == $0 || word.hasPrefix("\($0).") }) {
                    word = "Self" + word.dropFirst(spelling.count)
                } else if let qualifier = outer.first(where: word.hasPrefix) {
                    word = Swift.String(word.dropFirst(qualifier.count))
                }
                text += word
                word = ""
            }
            for character in shape {
                if character.isLetter || character.isNumber || character == "_" || character == "." {
                    word.append(character)
                } else {
                    close()
                    text.append(character)
                }
            }
            close()
            return text
        }

        static func qualified(_ name: Swift.String, in scope: Fleet.Source.Surface.Scope) -> Swift.String {
            scope.name.isEmpty ? name : "\(scope.name).\(name)"
        }

        private static func groups(_ token: TokenSyntax) -> Swift.Bool {
            guard token.tokenKind == .leftParen || token.tokenKind == .rightParen,
                let tuple = token.parent?.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first,
                only.firstName == nil, only.ellipsis == nil
            else { return false }
            var type = only.type
            while let attributed = type.as(AttributedTypeSyntax.self) { type = attributed.baseType }
            return !type.is(FunctionTypeSyntax.self)
        }

        static func normalized(_ node: some SyntaxProtocol) -> Swift.String {
            var text = ""
            var glued = true
            var skipping = false
            for token in node.tokens(viewMode: .sourceAccurate) {
                let word = token.text
                if word == "@" {
                    skipping = true
                    continue
                }
                if skipping {
                    skipping = false
                    continue
                }
                if Self.modules.contains(word), let next = token.nextToken(viewMode: .sourceAccurate)?.text,
                    next == "." || next == "::"
                {
                    continue
                }
                if word == "." || word == "::", let previous = token.previousToken(viewMode: .sourceAccurate)?.text,
                    Self.modules.contains(previous)
                {
                    continue
                }
                if word == "any" || word == "sending" || Self.groups(token) { continue }
                let glue = word == "." || word == "::"
                if !glued, !glue { text += " " }
                text += word
                glued = glue
            }
            return text
        }
    }
#endif
