#if Command
    import Path
    import Rule
    import Rule_Counted
    import SwiftSyntax

    extension Rule.Conformance {
        final class Reader: SyntaxVisitor {
            struct Scope {
                let name: Swift.String
                let open: Swift.Bool
                let defaultPublic: Swift.Bool
            }

            let file: Path::Path
            var reading = Rule.Conformance.Reading()
            var scopes: [Scope] = []
            var conditions: [Swift.String] = []
            var traited = false
            var clause: Swift.Int?
            var guards: [Swift.String] = []

            init(file: Path::Path, viewMode: SyntaxTreeViewMode) {
                self.file = file
                super.init(viewMode: viewMode)
            }

            var nesting: Swift.String { scopes.map(\.name).joined(separator: ".") }

            func type(
                name: Swift.String,
                kind: Rule.Conformance.Subject.Kind,
                modifiers: DeclModifierListSyntax,
                attributes: AttributeListSyntax,
                generics: GenericParameterClauseSyntax?,
                where clause: GenericWhereClauseSyntax?,
                inherits: InheritanceClauseSyntax?,
                members: MemberBlockSyntax,
                written: Swift.String
            ) {
                let full = (scopes.isEmpty ? "" : nesting + ".") + name
                let parameters: [Swift.String]? =
                    generics.map { clause in
                        clause.parameters.contains { $0.specifier != nil } ? nil : clause.parameters.map(\.name.text)
                    } ?? []
                reading.shapes[Rule.Conformance.key(full)] = parameters
                reading.requirements[Rule.Conformance.key(full)] = Self.requirements(generics, where: clause)
                reading.stored.append(Self.stored(Rule.Conformance.key(full), in: members))
                let enclosing = scopes.last
                let marked = Self.has(modifiers, ["public", "open"])
                let visible =
                    (marked || (enclosing?.defaultPublic == true && !Self.has(modifiers, Self.access)))
                    && (enclosing?.open ?? true) && !Self.hidden(attributes) && !name.hasPrefix("_")
                scopes.append(.init(name: name, open: visible, defaultPublic: false))
                guard visible else { return }
                let (declared, sendable) = Self.protocols(inherits)
                reading.subjects.append(
                    .init(
                        name: full,
                        kind: kind,
                        file: file,
                        frozen: attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "frozen" },
                        parameters: parameters,
                        inhabited: kind == .struct || Self.hasCase(members.members),
                        condition: conditions.isEmpty ? nil : conditions.joined(separator: " && "),
                        clause: self.clause,
                        nested: guards.isEmpty ? nil : guards.joined(separator: " && "),
                        holdsWeakly: Self.holdsWeakly(members.members),
                        deinitializes: Self.deinitializes(members.members),
                        declared: declared,
                        sendableWritten: sendable,
                        written: sendable ? [written] : []
                    )
                )
            }

            override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
                type(
                    name: node.name.text,
                    kind: .struct,
                    modifiers: node.modifiers,
                    attributes: node.attributes,
                    generics: node.genericParameterClause,
                    where: node.genericWhereClause,
                    inherits: node.inheritanceClause,
                    members: node.memberBlock,
                    written: Self.written(node, before: node.memberBlock)
                )
                return .visitChildren
            }
            override func visitPost(_ node: StructDeclSyntax) { scopes.removeLast() }

            override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
                type(
                    name: node.name.text,
                    kind: .enum,
                    modifiers: node.modifiers,
                    attributes: node.attributes,
                    generics: node.genericParameterClause,
                    where: node.genericWhereClause,
                    inherits: node.inheritanceClause,
                    members: node.memberBlock,
                    written: Self.written(node, before: node.memberBlock)
                )
                return .visitChildren
            }
            override func visitPost(_ node: EnumDeclSyntax) { scopes.removeLast() }

            override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
                let full = (scopes.isEmpty ? "" : nesting + ".") + node.name.text
                reading.shapes[Rule.Conformance.key(full)] = node.genericParameterClause.map { $0.parameters.map(\.name.text) } ?? []
                if node.genericParameterClause == nil { reading.classes[Rule.Conformance.key(full)] = full }
                return .skipChildren
            }

            override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
            override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
                reading.protocols.insert(Rule.Conformance.key((scopes.isEmpty ? "" : nesting + ".") + node.name.text))
                return .skipChildren
            }
            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                if node.name.text == "==", !scopes.isEmpty { reading.equated.insert(Rule.Conformance.key(nesting)) }
                return member(node)
            }
            override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { member(node) }
            override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind { member(node) }
            override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { member(node) }
            override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
                if node.path.trimmedDescription == "SwiftSyntax" { reading.importsSyntax = true }
                return .skipChildren
            }

            func member(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
                guard !scopes.isEmpty else { return .skipChildren }
                let marks = Marks(viewMode: viewMode)
                marks.walk(node)
                if !marks.names.isEmpty { reading.marked[Rule.Conformance.key(nesting), default: []].formUnion(marks.names) }
                return .skipChildren
            }
            override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

            override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
                guard scopes.isEmpty else { return .skipChildren }
                let extended = node.extendedType.trimmedDescription
                if node.inheritanceClause != nil {
                    let (protocols, sendable) = Self.protocols(node.inheritanceClause)
                    reading.extensions.append(
                        .init(
                            type: Rule.Conformance.key(extended),
                            protocols: protocols,
                            sendableWritten: sendable && node.genericWhereClause == nil && !traited,
                            written: Self.written(node, before: node.memberBlock)
                        )
                    )
                }
                scopes.append(
                    .init(
                        name: extended,
                        open: !Self.hidden(node.attributes) && !Self.has(node.modifiers, ["private", "fileprivate", "internal", "package"]),
                        defaultPublic: Self.has(node.modifiers, ["public"])
                    )
                )
                return .visitChildren
            }
            override func visitPost(_ node: ExtensionDeclSyntax) {
                if scopes.count == 1 { scopes.removeLast() }
            }

            override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
                var earlier: [Swift.String] = []
                var embeddedOnly = false
                let outer = (traited: traited, clause: clause, guards: guards)
                defer { (traited, clause, guards) = outer }
                var refused: [Swift.String] = []
                let clauses = Swift.Array(node.clauses)
                for (index, clause) in clauses.enumerated() {
                    let written = clause.condition.map { $0.trimmedDescription.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
                    if scopes.isEmpty {
                        let next = clauses.indices.contains(index + 1) ? clauses[index + 1].poundKeyword : node.poundEndif
                        self.clause = reading.clauses.count
                        reading.clauses.append(next.positionAfterSkippingLeadingTrivia.utf8Offset)
                    } else {
                        guards = outer.guards + refused + (written.map { ["(\($0))"] } ?? [])
                    }
                    if let written { refused.append("!(\(written))") }
                    let compact = written.map { $0.filter { !$0.isWhitespace } }
                    let platform = written.flatMap { Rule.Counted.Declaration.isPlatform($0) ? $0 : nil }
                    defer { if let platform { earlier.append("!(\(platform))") } }
                    if let compact, platform == nil, !compact.contains("hasFeature(") { traited = true }
                    if compact == "hasFeature(Embedded)" { continue }
                    if !embeddedOnly {
                        let saved = conditions
                        conditions += earlier + (platform.map { ["(\($0))"] } ?? [])
                        walk(clause)
                        conditions = saved
                    }
                    if compact == "!hasFeature(Embedded)" { embeddedOnly = true }
                }
                return .skipChildren
            }

            static func requirements(_ generics: GenericParameterClauseSyntax?, where clause: GenericWhereClauseSyntax?) -> [Swift.String] {
                guard let generics else { return [] }
                return generics.parameters.map { parameter in
                    var required = parameter.inheritedType?.trimmedDescription ?? ""
                    for element in clause?.requirements ?? [] {
                        if case .conformanceRequirement(let conformance) = element.requirement,
                            conformance.leftType.trimmedDescription == parameter.name.text
                        {
                            required += " & " + conformance.rightType.trimmedDescription
                        }
                    }
                    return required
                }
            }

            static let access = ["private", "fileprivate", "internal", "package", "public", "open"]

            static func has(_ modifiers: DeclModifierListSyntax, _ names: [Swift.String]) -> Swift.Bool {
                modifiers.contains { names.contains($0.name.text) && $0.detail == nil }
            }

            static func hidden(_ attributes: AttributeListSyntax) -> Swift.Bool {
                attributes.contains { element in
                    guard let attribute = element.as(AttributeSyntax.self) else { return false }
                    let name = attribute.attributeName.trimmedDescription
                    if name == "_spi" { return true }
                    guard name == "available" else { return false }
                    let text = attribute.arguments?.trimmedDescription ?? ""
                    return text.contains("deprecated") || text.contains("unavailable") || text.contains("obsoleted")
                }
            }

            static func written(_ node: some SyntaxProtocol, before members: MemberBlockSyntax) -> Swift.String {
                node.tokens(viewMode: .sourceAccurate).prefix { $0.position < members.position }.map(\.text).joined(separator: " ")
            }

            static func stored(_ owner: Swift.String, in block: MemberBlockSyntax) -> Rule.Conformance.Stored {
                let leaves = Leaves(viewMode: .sourceAccurate)
                var names: Swift.Set<Swift.String> = []
                func read(_ members: MemberBlockItemListSyntax) {
                    for item in members {
                        if let variable = item.decl.as(VariableDeclSyntax.self), !Self.has(variable.modifiers, ["static", "class", "lazy"]) {
                            for binding in variable.bindings where Self.stores(binding) {
                                names.insert(Rule.Conformance.key(binding.pattern.trimmedDescription))
                                if let annotation = binding.typeAnnotation { leaves.walk(annotation.type) }
                            }
                        } else if let cases = item.decl.as(EnumCaseDeclSyntax.self) {
                            for parameter in cases.elements.compactMap(\.parameterClause).flatMap(\.parameters) { leaves.walk(parameter.type) }
                        } else if let config = item.decl.as(IfConfigDeclSyntax.self) {
                            for clause in config.clauses { if case .decls(let decls) = clause.elements { read(decls) } }
                        }
                    }
                }
                read(block.members)
                return .init(owner: owner, names: names, types: leaves.types, end: block.rightBrace.positionAfterSkippingLeadingTrivia.utf8Offset)
            }

            static func stores(_ binding: PatternBindingSyntax) -> Swift.Bool {
                switch binding.accessorBlock?.accessors {
                case nil: true
                case .getter: false
                case .accessors(let accessors): accessors.allSatisfy { ["willSet", "didSet"].contains($0.accessorSpecifier.text) }
                }
            }

            static func hasCase(_ members: MemberBlockItemListSyntax) -> Swift.Bool {
                members.contains { item in
                    if item.decl.is(EnumCaseDeclSyntax.self) { return true }
                    guard let config = item.decl.as(IfConfigDeclSyntax.self) else { return false }
                    return config.clauses.contains { clause in
                        guard case .decls(let decls) = clause.elements else { return false }
                        return hasCase(decls)
                    }
                }
            }

            static func holdsWeakly(_ members: MemberBlockItemListSyntax) -> Swift.Bool {
                members.contains { item in
                    if let variable = item.decl.as(VariableDeclSyntax.self) {
                        let names = variable.modifiers.map(\.name.text)
                        return !names.contains("static") && (names.contains("weak") || names.contains("unowned"))
                    }
                    guard let config = item.decl.as(IfConfigDeclSyntax.self) else { return false }
                    return config.clauses.contains { clause in
                        guard case .decls(let decls) = clause.elements else { return false }
                        return holdsWeakly(decls)
                    }
                }
            }

            static func deinitializes(_ members: MemberBlockItemListSyntax) -> Swift.Bool {
                members.contains { item in
                    if item.decl.is(DeinitializerDeclSyntax.self) { return true }
                    guard let config = item.decl.as(IfConfigDeclSyntax.self) else { return false }
                    return config.clauses.contains { clause in
                        guard case .decls(let decls) = clause.elements else { return false }
                        return deinitializes(decls)
                    }
                }
            }

            static func protocols(_ clause: InheritanceClauseSyntax?) -> (names: Swift.Set<Swift.String>, sendable: Swift.Bool) {
                guard let clause else { return ([], false) }
                var names: Swift.Set<Swift.String> = []
                var sendable = false
                for inherited in clause.inheritedTypes {
                    if let attributed = inherited.type.as(AttributedTypeSyntax.self) {
                        names.insert(Rule.Conformance.key(attributed.baseType.trimmedDescription))
                        continue
                    }
                    for part in inherited.type.trimmedDescription.split(separator: "&") {
                        let name = Rule.Conformance.key(Swift.String(part))
                        guard !name.hasPrefix("~"), !name.isEmpty else { continue }
                        names.insert(name)
                        if name == "Sendable" { sendable = true }
                    }
                }
                return (names, sendable)
            }
        }
    }
#endif
