#if Command
    internal import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Required {
        package static func admitted(in texts: some Swift.Sequence<Swift.String>) -> Swift.Set<Swift.String> {
            let admissions = Admissions(viewMode: .sourceAccurate)
            for text in texts { admissions.walk(Parser.parse(source: text)) }
            return admissions.admitted()
        }
    }

    final class Admissions: SyntaxVisitor {
        static let harmless: Swift.Set<Swift.String> = ["frozen", "usableFromInline", "available"]

        var structs: [(path: [Swift.String], condition: Swift.String?)] = []
        var initializers: [(path: [Swift.String], admission: Fleet.Required.Admission)] = []
        var doubted: [[Swift.String]] = []

        static func isSame(_ first: [Swift.String], _ second: [Swift.String]) -> Swift.Bool {
            !first.isEmpty && !second.isEmpty
                && (first.reversed().starts(with: second.reversed()) || second.reversed().starts(with: first.reversed()))
        }

        func admitted() -> Swift.Set<Swift.String> {
            var refused: Swift.Set<Swift.String> = []
            var found: Swift.Set<Swift.String> = []
            let named = Dictionary(grouping: initializers, by: \.path.last)
            let marked = Dictionary(grouping: doubted, by: \.last)
            for declared in structs {
                let name = declared.path.joined(separator: ".")
                guard let condition = declared.condition,
                    marked[declared.path.last, default: []].allSatisfy({ !Self.isSame($0, declared.path) }),
                    named[declared.path.last, default: []].allSatisfy({ entry in
                        !Self.isSame(entry.path, declared.path) || entry.admission == .checked(condition) || entry.admission == .delegating
                    })
                else {
                    refused.insert(name)
                    continue
                }
                found.insert(name)
            }
            return found.subtracting(refused)
        }

        func doubt(_ path: [Swift.String], attributes: AttributeListSyntax, inheritance: InheritanceClauseSyntax?) {
            let isMarked = attributes.contains { element in
                guard let attribute = element.as(AttributeSyntax.self) else { return true }
                return !Self.harmless.contains(attribute.attributeName.trimmedDescription)
            }
            let isDecoded = inheritance?.inheritedTypes.contains { inherited in
                ["Codable", "Decodable"].contains { inherited.type.trimmedDescription.hasSuffix($0) }
            }
            if isMarked || isDecoded == true { doubted.append(path) }
        }

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            let path = Reader.enclosing(Syntax(node)) + [Reader.plain(node.name)]
            doubt(path, attributes: node.attributes, inheritance: node.inheritanceClause)
            structs.append((path, Self.condition(of: node.memberBlock.members)))
            return .visitChildren
        }

        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            if let path = Reader.components(node.extendedType) { doubt(path, attributes: node.attributes, inheritance: node.inheritanceClause) }
            return .visitChildren
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            initializers.append((Reader.enclosing(Syntax(node)), Self.admission(node)))
            return .skipChildren
        }

        static func condition(of members: MemberBlockItemListSyntax) -> Swift.String? {
            var stored: [(name: Swift.String, type: Swift.String, isFixed: Swift.Bool)] = []
            var found: [Swift.String] = []
            var types: [Swift.String] = []
            for member in members {
                if member.decl.is(IfConfigDeclSyntax.self) || member.decl.is(MacroExpansionDeclSyntax.self) { return nil }
                if let variable = member.decl.as(VariableDeclSyntax.self), !variable.modifiers.contains(where: { $0.name.text == "static" }) {
                    for binding in variable.bindings where binding.accessorBlock == nil {
                        guard let name = binding.pattern.as(IdentifierPatternSyntax.self), let type = binding.typeAnnotation?.type else { return nil }
                        let isFixed = variable.bindingSpecifier.text == "let" && binding.initializer == nil && variable.attributes.isEmpty
                        stored.append((Reader.plain(name.identifier), type.trimmedDescription, isFixed))
                    }
                }
                guard let node = member.decl.as(InitializerDeclSyntax.self), node.optionalMark != nil,
                    node.signature.parameterClause.parameters.count == 1, let parameter = node.signature.parameterClause.parameters.first,
                    Reader.plain(parameter.firstName) == "rawValue", case .checked(let condition) = admission(node)
                else { continue }
                found.append(condition)
                types.append(parameter.type.trimmedDescription)
            }
            guard stored.count == 1, let only = stored.first, only.name == "rawValue", only.isFixed, found.count == 1, types == [only.type]
            else { return nil }
            return found.first
        }

        static func admission(_ node: InitializerDeclSyntax) -> Fleet.Required.Admission {
            let parameters = node.signature.parameterClause.parameters
            guard let statements = node.body?.statements else { return .other }
            if statements.count == 1, let item = statements.first, case .expr(var expression) = item.item {
                if let forced = expression.as(ForceUnwrapExprSyntax.self) { expression = forced.expression }
                guard let call = expression.as(FunctionCallExprSyntax.self), call.calledExpression.trimmedDescription == "self.init",
                    call.trailingClosure == nil, call.arguments.count == 1, call.arguments.first?.label?.text == "rawValue"
                else { return .other }
                return .delegating
            }
            guard parameters.count == 1, let parameter = parameters.first, statements.count == 2, let check = statements.first,
                let store = statements.last.flatMap(Reader.assignment), store.property == "rawValue",
                Reader.reference(store.value, among: [Reader.name(parameter)]) != nil,
                let condition = condition(check.item, taking: Reader.name(parameter))
            else { return .other }
            return .checked(condition)
        }

        static func condition(_ item: CodeBlockItemSyntax.Item, taking parameter: Swift.String) -> Swift.String? {
            if case .expr(let expression) = item {
                guard let call = expression.as(FunctionCallExprSyntax.self), call.calledExpression.trimmedDescription == "precondition",
                    call.trailingClosure == nil, let first = call.arguments.first, first.label == nil
                else { return nil }
                return spelled(first.expression, taking: parameter)
            }
            var statement: StmtSyntax?
            if case .stmt(let found) = item { statement = found }
            guard let node = statement?.as(GuardStmtSyntax.self), node.body.statements.count == 1,
                node.body.statements.first?.trimmedDescription == "return nil"
            else { return nil }
            var conditions: [Swift.String] = []
            for element in node.conditions {
                guard case .expression(let expression) = element.condition else { return nil }
                conditions.append(spelled(expression, taking: parameter))
            }
            return conditions.joined(separator: " , ")
        }

        static func spelled(_ expression: ExprSyntax, taking parameter: Swift.String) -> Swift.String {
            let words = expression.tokens(viewMode: .sourceAccurate).map { token in
                let isReference =
                    token.parent?.is(DeclReferenceExprSyntax.self) == true
                    && token.parent?.parent?.as(MemberAccessExprSyntax.self)?.declName.baseName.id != token.id
                return isReference && Reader.plain(token) == parameter ? "$" : token.text
            }
            return words.joined(separator: " ")
        }
    }
#endif
