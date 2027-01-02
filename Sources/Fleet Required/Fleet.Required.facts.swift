#if Command
    package import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Required {
        package static func facts(in text: Swift.String) -> [Fleet.Required.Fact] {
            let tree = Parser.parse(source: text)
            let reader = Reader(tree: tree)
            reader.walk(tree)
            return reader.facts
        }

        package static func spans(in text: Swift.String) -> [Fleet.Required.Span] {
            let tree = Parser.parse(source: text)
            let reader = Reader(tree: tree)
            reader.walk(tree)
            return reader.spans
        }

        static func base(_ name: Swift.String) -> Swift.String {
            let plain = name.filter { $0 != "`" }
            guard let first = plain.first, first.isLetter || first == "_", let open = plain.firstIndex(of: "(") else {
                return plain.split(separator: "(_:", maxSplits: 1, omittingEmptySubsequences: false).prefix(1).joined()
            }
            return Swift.String(plain[..<open])
        }
    }

    final class Reader: SyntaxVisitor {
        let converter: SourceLocationConverter
        var facts: [Fleet.Required.Fact] = []
        var spans: [Fleet.Required.Span] = []
        var types: [Swift.Bool] = []

        init(tree: SourceFileSyntax) {
            converter = SourceLocationConverter(fileName: "", tree: tree)
            super.init(viewMode: .sourceAccurate)
        }

        func line(_ position: AbsolutePosition) -> Swift.Int { converter.location(for: position).line }

        func record(_ node: some SyntaxProtocol, name: TokenSyntax, called: Swift.String? = nil, attributes: AttributeListSyntax, body: CodeBlockSyntax? = nil) {
            let isTest = attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription.split(separator: ".").last == "Test" }
            let signs = Signs(viewMode: .sourceAccurate)
            signs.walk(node)
            spans.append(
                .init(
                    name: called ?? name.text.filter { $0 != "`" },
                    line: line(name.positionAfterSkippingLeadingTrivia),
                    first: line(node.positionAfterSkippingLeadingTrivia),
                    last: line(node.endPositionBeforeTrailingTrivia),
                    role: isTest ? .test : signs.tests ? .suite : .helper,
                    expects: signs.expects,
                    refuses: signs.refuses,
                    compares: signs.compares,
                    body: isTest ? body.flatMap(Fleet.Required.Body.init) : nil
                )
            )
        }

        func add(
            _ name: TokenSyntax,
            called: Swift.String? = nil,
            _ body: Fleet.Required.Fact.Body,
            settable: Swift.Bool = false,
            failable: Swift.Bool = false,
            literal: Swift.Bool = false,
            handover: Swift.Bool = false,
            construction: Fleet.Required.Construction? = nil,
            delegation: Fleet.Required.Delegation? = nil,
            handed: [Swift.String]? = nil,
            restatement: Fleet.Required.Restatement? = nil,
            keeping: Fleet.Required.Keeping? = nil,
            payload: Swift.String? = nil,
            isFixed: Swift.Bool = false,
            alias: Swift.String? = nil,
            isEveryValue: Swift.Bool = false,
            parts: [Swift.String]? = nil
        ) {
            facts.append(
                .init(
                    name: called ?? name.text.filter { $0 != "`" },
                    line: line(name.positionAfterSkippingLeadingTrivia),
                    body: body,
                    isSettable: settable,
                    isFailable: failable,
                    isLiteral: literal,
                    isHandover: handover,
                    construction: construction,
                    delegation: delegation,
                    handed: handed,
                    restatement: restatement,
                    keeping: keeping,
                    payload: payload,
                    isFixed: isFixed,
                    alias: alias,
                    isEveryValue: isEveryValue,
                    parts: parts
                )
            )
        }

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name, attributes: node.attributes)
            return .visitChildren
        }

        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name, attributes: node.attributes)
            return .visitChildren
        }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name, attributes: node.attributes)
            return .visitChildren
        }

        override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name, attributes: node.attributes)
            return .visitChildren
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.name, attributes: node.attributes, body: node.body)
            let construction = node.body.flatMap {
                Self.construction($0.statements, returning: node.signature.returnClause?.type, taking: node.signature.parameterClause.parameters)
            }
            var delegation = node.body.flatMap { Self.delegation($0.statements, taking: node.signature.parameterClause.parameters) }
            if delegation == nil, Self.nests(node) || Self.relays(node) { delegation = .forwarding }
            let value = node.body.flatMap { Self.only($0.statements) }
            let parameters = node.signature.parameterClause.parameters
            let isStatic = node.modifiers.contains { $0.name.text == "static" || $0.name.text == "class" }
            let handover = value.map { value in
                Self.handsOver(value, taking: parameters) || isStatic && Self.makes(value, taking: parameters, in: node)
            }
            let isMutating = node.modifiers.contains { $0.name.text == "mutating" } && node.signature.returnClause == nil
            let isSetter = isMutating && node.body.map { Self.sets($0.statements, taking: parameters, called: Self.plain(node.name)) } ?? false
            add(
                node.name,
                node.body.map { $0.statements.isEmpty ? .stored : isSetter ? .assigning : .written } ?? .absent,
                literal: value.map(Self.isLiteral) ?? false,
                handover: handover ?? false,
                construction: construction,
                delegation: delegation
            )
            return .skipChildren
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.initKeyword, attributes: node.attributes)
            let parameters = node.signature.parameterClause.parameters
            let body: Fleet.Required.Fact.Body =
                node.body.map { Self.stores($0.statements, taking: parameters) || Self.wraps($0.statements, taking: parameters) ? .assigning : .written } ?? .absent
            var delegation = node.body.flatMap { Self.delegation($0.statements, taking: node.signature.parameterClause.parameters) }
            if delegation == nil, Self.nests(node) || Self.relays(node) { delegation = .forwarding }
            let keeping = node.body.flatMap { Self.keeping($0.statements, taking: node.signature.parameterClause.parameters) }
            let restatement = node.optionalMark == nil && node.signature.parameterClause.parameters.isEmpty ? node.body.flatMap { Self.restatement(storing: $0.statements) } : nil
            add(node.initKeyword, body, failable: node.optionalMark != nil, delegation: delegation, restatement: restatement, keeping: keeping)
            return .skipChildren
        }

        override func visit(_ node: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            add(node.deinitKeyword, node.body.map { $0.statements.isEmpty ? .stored : .written } ?? .absent)
            return .skipChildren
        }

        override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
            record(node, name: node.subscriptKeyword, attributes: node.attributes)
            let accessors = Self.accessors(node.accessorBlock)
            add(
                node.subscriptKeyword,
                accessors.written ? .written : .absent,
                settable: accessors.settable,
                delegation: Self.relays(node) ? .forwarding : nil
            )
            return .skipChildren
        }

        override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            let isStatic = node.modifiers.contains { $0.name.text == "static" || $0.name.text == "class" }
            let isGlobal = node.parent?.parent?.is(CodeBlockItemListSyntax.self) == true
            for binding in node.bindings {
                guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
                record(node, name: pattern.identifier, attributes: node.attributes)
                let accessors = Self.accessors(binding.accessorBlock)
                let body: Fleet.Required.Fact.Body
                if binding.accessorBlock != nil {
                    body = accessors.written ? .written : .absent
                } else if isStatic || isGlobal {
                    body = binding.initializer.map { Self.isBare($0.value) ? .stored : Self.isConstant($0.value) ? .constant : .written } ?? .stored
                } else {
                    body = .stored
                }
                let getter = accessors.settable ? nil : Self.getter(binding.accessorBlock)
                let construction = getter.flatMap { Self.construction($0, returning: binding.typeAnnotation?.type, taking: []) }
                let value = binding.accessorBlock == nil ? binding.initializer.map { Self.bare($0.value) } : getter.flatMap(Self.only)
                add(
                    pattern.identifier,
                    body,
                    settable: accessors.settable,
                    literal: value.map(Self.isLiteral) ?? false,
                    handover: getter.flatMap(Self.only).map { Self.handsOver($0, taking: []) } ?? false,
                    construction: construction,
                    delegation: getter.map { Self.relays($0, called: Self.plain(pattern.identifier)) } == true ? .forwarding : nil,
                    handed: value.flatMap(Self.handed),
                    restatement: (isStatic || isGlobal) && !accessors.settable ? value.flatMap { Self.restatement($0, of: Self.plain(pattern.identifier)) } : nil,
                    keeping: isStatic && binding.accessorBlock == nil && value.map(Self.isList) == true ? .list : nil,
                    payload: getter.flatMap(Self.payload),
                    isFixed: binding.accessorBlock == nil ? node.bindingSpecifier.text == "let" : !accessors.settable,
                    alias: (isStatic || isGlobal) && !accessors.settable
                        ? value.flatMap { Self.alias($0, typed: binding.typeAnnotation?.type, in: Self.enclosing(Syntax(node))) } : nil,
                    isEveryValue: (isStatic || isGlobal) && !accessors.settable && Self.plain(pattern.identifier) == "allCases"
                        && value.map(Self.isBothTruths) == true,
                    parts: Self.route(node, binding)
                )
            }
            return .skipChildren
        }

        static func accessors(_ block: AccessorBlockSyntax?) -> (written: Swift.Bool, settable: Swift.Bool) {
            guard let block else { return (false, false) }
            guard case .accessors(let accessors) = block.accessors else { return (true, false) }
            let written = accessors.filter { $0.body != nil }
            let setting = ["set", "_modify", "modify", "mutate", "yielding mutate"]
            return (!written.isEmpty, written.contains { setting.contains($0.accessorSpecifier.text) })
        }

        static func getter(_ block: AccessorBlockSyntax?) -> CodeBlockItemListSyntax? {
            switch block?.accessors {
            case .getter(let statements): return statements

            case .accessors(let accessors):
                guard accessors.count == 1, let only = accessors.first, only.accessorSpecifier.text == "get" else { return nil }
                return only.body?.statements

            case nil: return nil
            }
        }

        static func payload(_ statements: CodeBlockItemListSyntax) -> Swift.String? {
            guard statements.count == 1, let item = statements.first?.item else { return nil }
            var expression = only(statements)
            if case .stmt(let statement) = item, let wrapped = statement.as(ExpressionStmtSyntax.self) { expression = wrapped.expression }
            guard let node = expression?.as(SwitchExprSyntax.self), bare(node.subject).trimmedDescription == "self" else { return nil }
            var taken: [Swift.String] = []
            var empty: Swift.Set<Swift.String> = []
            for element in node.cases {
                guard case .switchCase(let branch) = element, let value = only(branch.statements) else { return nil }
                let isNil = value.is(NilLiteralExprSyntax.self)
                guard case .case(let label) = branch.label else {
                    guard isNil else { return nil }
                    continue
                }
                guard label.caseItems.count == 1, let entry = label.caseItems.first, entry.whereClause == nil,
                    let found = pattern(entry.pattern)
                else { return nil }
                if isNil {
                    guard found.binding == nil else { return nil }
                    empty.insert(found.name)
                } else {
                    guard let binding = found.binding, value.as(DeclReferenceExprSyntax.self)?.baseName.text == binding else { return nil }
                    taken.append(found.name)
                }
            }
            guard taken.count == 1, let only = taken.first, !empty.contains(only) else { return nil }
            return only
        }

        static func pattern(_ pattern: PatternSyntax) -> (name: Swift.String, binding: Swift.String?)? {
            let outer = pattern.as(ValueBindingPatternSyntax.self)
            guard let expression = (outer?.pattern ?? pattern).as(ExpressionPatternSyntax.self)?.expression else { return nil }
            if let member = expression.as(MemberAccessExprSyntax.self), member.base == nil { return (plain(member.declName.baseName), nil) }
            guard let call = expression.as(FunctionCallExprSyntax.self), let member = call.calledExpression.as(MemberAccessExprSyntax.self),
                member.base == nil, call.arguments.count == 1, let argument = call.arguments.first?.expression
            else { return nil }
            let name = plain(member.declName.baseName)
            if argument.is(DiscardAssignmentExprSyntax.self) { return (name, nil) }
            if let inner = argument.as(PatternExprSyntax.self)?.pattern.as(ValueBindingPatternSyntax.self) {
                guard let bound = inner.pattern.as(IdentifierPatternSyntax.self) else { return nil }
                return (name, bound.identifier.text)
            }
            guard outer != nil else { return nil }
            let bound =
                argument.as(PatternExprSyntax.self)?.pattern.as(IdentifierPatternSyntax.self)?.identifier
                ?? argument.as(DeclReferenceExprSyntax.self)?.baseName
            return bound.map { (name, $0.text) }
        }

        static func only(_ statements: CodeBlockItemListSyntax) -> ExprSyntax? {
            guard statements.count == 1, let item = statements.first?.item else { return nil }
            if case .expr(let expression) = item { return bare(expression) }
            guard case .stmt(let statement) = item, let expression = statement.as(ReturnStmtSyntax.self)?.expression else { return nil }
            return bare(expression)
        }

        static func construction(
            _ statements: CodeBlockItemListSyntax,
            returning type: TypeSyntax?,
            taking parameters: FunctionParameterListSyntax
        ) -> Fleet.Required.Construction? {
            guard let type, let call = only(statements)?.as(FunctionCallExprSyntax.self), call.additionalTrailingClosures.isEmpty,
                !call.arguments.isEmpty || call.trailingClosure != nil, let built = built(call.calledExpression),
                parameters.allSatisfy({ isClosure($0.type) })
            else { return nil }
            let closures = Swift.Set(parameters.map(name))
            var taken: Swift.Set<Swift.String> = []
            for argument in call.arguments {
                let value = bare(argument.expression)
                if let name = value.as(DeclReferenceExprSyntax.self).map({ plain($0.baseName) }), name.first?.isUppercase != true {
                    taken.insert(name)
                    continue
                }
                guard let member = value.as(MemberAccessExprSyntax.self), let base = member.base,
                    member.declName.baseName.text == "self" ? isType(base) : base.trimmedDescription == "self"
                else { return nil }
            }
            if let closure = call.trailingClosure {
                guard closure.signature == nil, let made = only(closure.statements)?.as(FunctionCallExprSyntax.self), made.arguments.isEmpty,
                    made.trailingClosure == nil
                else { return nil }
                if let name = made.calledExpression.as(DeclReferenceExprSyntax.self).map({ plain($0.baseName) }), closures.contains(name) {
                    taken.insert(name)
                } else if !isType(made.calledExpression) {
                    return nil
                }
            }
            guard closures.isSubset(of: taken) else { return nil }
            if type.as(SomeOrAnyTypeSyntax.self) != nil { return .init(built: built, declared: nil) }
            return components(type).map { .init(built: built, declared: $0) }
        }

        static func delegation(
            _ statements: CodeBlockItemListSyntax,
            taking parameters: FunctionParameterListSyntax
        ) -> Fleet.Required.Delegation? {
            guard statements.count == 1, let item = statements.first, !item.trimmedDescription.contains("\n"),
                var expression = assigned(item) ?? only(statements)
            else { return nil }
            while let inner = expression.as(TryExprSyntax.self)?.expression ?? expression.as(AwaitExprSyntax.self)?.expression {
                expression = bare(inner)
            }
            if let member = expression.as(MemberAccessExprSyntax.self), member.base.map(isType) ?? true { return .fixed }
            let names = Swift.Set(parameters.map(name))
            if filters(expression, names: names) { return .filtering }
            guard let call = expression.as(FunctionCallExprSyntax.self), isDistinct(parameters) else { return nil }
            var passage = Passage(names: names, isBinding: call.calledExpression.trimmedDescription == "self.init")
            guard passes(expression, &passage), names.isSubset(of: passage.passed), passage.others <= 1, !names.isEmpty || passage.constants == 0
            else { return nil }
            return .forwarding
        }

        static func nests(_ node: FunctionDeclSyntax) -> Swift.Bool {
            guard node.modifiers.contains(where: { $0.name.text == "static" || $0.name.text == "class" }), let body = node.body,
                let value = only(body.statements), let result = node.signature.returnClause.flatMap({ components($0.type) })
            else { return false }
            let own = enclosing(Syntax(node))
            guard isOwn(result, in: own), let call = unwrapped(value).as(FunctionCallExprSyntax.self),
                let built = built(call.calledExpression), built.isEmpty || isOwn(built, in: own)
            else { return false }
            return nests(value, taking: node.signature.parameterClause.parameters, in: own)
        }

        static func nests(_ node: InitializerDeclSyntax) -> Swift.Bool {
            guard let statements = node.body?.statements, statements.count == 1, let item = statements.first else { return false }
            var value: ExprSyntax?
            if case .expr(let expression) = item.item, let sequence = bare(expression).as(SequenceExprSyntax.self) {
                guard sequence.elements.first?.trimmedDescription == "self" else { return false }
                value = assigned(item)
            } else if let call = only(statements),
                unwrapped(call).as(FunctionCallExprSyntax.self)?.calledExpression.trimmedDescription == "self.init"
            {
                value = call
            }
            let parameters = node.signature.parameterClause.parameters
            return value.map { nests($0, taking: parameters, in: enclosing(Syntax(node))) } ?? false
        }

        static func nests(_ expression: ExprSyntax, taking parameters: FunctionParameterListSyntax, in own: [Swift.String]) -> Swift.Bool {
            let names = Swift.Set(parameters.map(name))
            let expression = unwrapped(expression)
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, !call.arguments.isEmpty else { return false }
            var passed: [Swift.String] = []
            var isNested = false
            if call.calledExpression.trimmedDescription == "self.init" || built(call.calledExpression) != nil {
                var isRenamed = false
                for argument in call.arguments {
                    let value = bare(argument.expression)
                    if value.is(FunctionCallExprSyntax.self) {
                        guard constructs(value, names: names, in: own, passed: &passed) else { return false }
                        isNested = true
                    } else {
                        guard let name = reference(value, among: names) else { return false }
                        if argument.label.map(plain) != name { isRenamed = true }
                        passed.append(name)
                    }
                }
                if isRenamed, !isDistinct(parameters) { return false }
            } else {
                guard constructs(expression, names: names, in: own, passed: &passed) else { return false }
                isNested = true
            }
            return isNested && passed.count == names.count && Swift.Set(passed) == names
        }

        static func constructs(
            _ expression: ExprSyntax,
            names: Swift.Set<Swift.String>,
            in own: [Swift.String],
            passed: inout [Swift.String]
        ) -> Swift.Bool {
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, !call.arguments.isEmpty else { return false }
            if let member = call.calledExpression.as(MemberAccessExprSyntax.self), member.base == nil, member.declName.baseName.text != "init" {
                guard call.arguments.count == 1, let argument = call.arguments.first, argument.label == nil else { return false }
                return constructs(bare(argument.expression), names: names, in: own, passed: &passed)
            }
            guard let built = built(call.calledExpression),
                built.isEmpty || built.first == "Self" || isOwn(Swift.Array(built.dropLast()), in: own)
            else { return false }
            for argument in call.arguments {
                let value = bare(argument.expression)
                if value.is(FunctionCallExprSyntax.self) {
                    guard constructs(value, names: names, in: own, passed: &passed) else { return false }
                } else {
                    guard let name = reference(value, among: names), argument.label.map(plain) == name else { return false }
                    passed.append(name)
                }
            }
            return true
        }

        static func reference(_ expression: ExprSyntax, among names: Swift.Set<Swift.String>) -> Swift.String? {
            guard let node = expression.as(DeclReferenceExprSyntax.self), node.argumentNames == nil else { return nil }
            let name = plain(node.baseName)
            return names.contains(name) ? name : nil
        }

        static func unwrapped(_ expression: ExprSyntax) -> ExprSyntax {
            if let node = expression.as(TryExprSyntax.self) { return unwrapped(bare(node.expression)) }
            if let node = expression.as(AwaitExprSyntax.self) { return unwrapped(bare(node.expression)) }
            return expression
        }

        static func isOwn(_ path: [Swift.String], in own: [Swift.String]) -> Swift.Bool {
            path == ["Self"] || !path.isEmpty && own.reversed().starts(with: path.reversed())
        }

        static func filters(_ expression: ExprSyntax, names: Swift.Set<Swift.String>) -> Swift.Bool {
            guard names.count == 1, let call = expression.as(FunctionCallExprSyntax.self), call.arguments.isEmpty,
                call.additionalTrailingClosures.isEmpty, ["where", "self.where", "filter", "self.filter"].contains(call.calledExpression.trimmedDescription),
                let closure = call.trailingClosure, closure.signature == nil, let condition = only(closure.statements),
                let sides = compared(condition), root(sides.column) == "$0", let value = root(sides.value)
            else { return false }
            return names.contains(value)
        }

        static func compared(_ expression: ExprSyntax) -> (column: ExprSyntax, value: ExprSyntax)? {
            if let sequence = expression.as(SequenceExprSyntax.self), case let elements = Swift.Array(sequence.elements), elements.count == 3,
                elements[1].as(BinaryOperatorExprSyntax.self)?.operator.text == "=="
            {
                return (elements[0], elements[2])
            }
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, call.arguments.count == 1,
                let argument = call.arguments.first, argument.label == nil,
                let member = call.calledExpression.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "eq", let column = member.base
            else { return nil }
            return (column, argument.expression)
        }

        static func root(_ expression: ExprSyntax) -> Swift.String? {
            if let node = expression.as(DeclReferenceExprSyntax.self) { return plain(node.baseName) }
            return expression.as(MemberAccessExprSyntax.self)?.base.flatMap(root)
        }

        static func assigned(_ item: CodeBlockItemSyntax) -> ExprSyntax? {
            guard case .expr(let expression) = item.item, let sequence = bare(expression).as(SequenceExprSyntax.self), case let elements = Swift.Array(sequence.elements),
                elements.count == 3
            else { return nil }
            guard elements[1].is(AssignmentExprSyntax.self) else { return nil }
            let isMember = elements[0].as(MemberAccessExprSyntax.self)?.base?.trimmedDescription == "self"
            guard isMember || elements[0].trimmedDescription == "self" else { return nil }
            let value = bare(elements[2])
            guard !isMember || value.is(FunctionCallExprSyntax.self) else { return nil }
            return value
        }

        static func passes(_ expression: ExprSyntax, _ passage: inout Passage) -> Swift.Bool {
            let value = bare(expression)
            if let node = value.as(DeclReferenceExprSyntax.self) {
                passage.passed.insert(plain(node.baseName))
                return true
            }
            if let node = value.as(GenericSpecializationExprSyntax.self) { return passes(node.expression, &passage) }
            if let node = value.as(MemberAccessExprSyntax.self) { return node.base.map { passes($0, &passage) } ?? true }
            guard let call = value.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, passes(call.calledExpression, &passage)
            else { return false }
            return call.arguments.allSatisfy { takes($0.expression, &passage) }
        }

        static func takes(_ argument: ExprSyntax, _ passage: inout Passage) -> Swift.Bool {
            var taken = bare(argument)
            if let node = taken.as(InOutExprSyntax.self) { taken = bare(node.expression) }
            if passage.isBinding { taken = bound(taken, names: passage.names) ?? taken }
            guard taken.is(DeclReferenceExprSyntax.self) || taken.is(MemberAccessExprSyntax.self) else { return false }
            if let name = taken.as(DeclReferenceExprSyntax.self).map({ plain($0.baseName) }), passage.names.contains(name) {
                passage.passed.insert(name)
                return true
            }
            if isConstant(taken) {
                passage.constants += 1
            } else if !isType(taken) || taken.is(MemberAccessExprSyntax.self) {
                passage.others += 1
            }
            return passes(taken, &passage)
        }

        static func bound(_ expression: ExprSyntax, names: Swift.Set<Swift.String>) -> ExprSyntax? {
            if let closure = expression.as(ClosureExprSyntax.self) {
                guard closure.signature == nil, let value = only(closure.statements),
                    let name = value.as(DeclReferenceExprSyntax.self).map({ plain($0.baseName) }), names.contains(name)
                else { return nil }
                return value
            }
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, call.arguments.count == 1,
                let argument = call.arguments.first, argument.label == nil, let built = built(call.calledExpression), let type = built.last,
                !["Int", "UInt", "Float", "Double", "Bool", "Character"].contains(where: type.hasPrefix),
                let name = argument.expression.as(DeclReferenceExprSyntax.self).map({ plain($0.baseName) }), names.contains(name)
            else { return nil }
            return argument.expression
        }

        static func isClosure(_ type: TypeSyntax) -> Swift.Bool {
            if let node = type.as(AttributedTypeSyntax.self) { return isClosure(node.baseType) }
            return type.is(FunctionTypeSyntax.self)
        }

        static func built(_ expression: ExprSyntax) -> [Swift.String]? {
            if let node = expression.as(GenericSpecializationExprSyntax.self) { return built(node.expression) }
            if let node = expression.as(DeclReferenceExprSyntax.self) { return isType(expression) ? [plain(node.baseName)] : nil }
            guard let member = expression.as(MemberAccessExprSyntax.self) else { return nil }
            if member.declName.baseName.text == "init" {
                guard let base = member.base else { return [] }
                return built(base)
            }
            guard isType(expression), let base = member.base else { return nil }
            return path(base).map { $0 + [plain(member.declName.baseName)] }
        }

        static func path(_ expression: ExprSyntax) -> [Swift.String]? {
            if let node = expression.as(GenericSpecializationExprSyntax.self) { return path(node.expression) }
            if let node = expression.as(DeclReferenceExprSyntax.self) { return [plain(node.baseName)] }
            guard let member = expression.as(MemberAccessExprSyntax.self), let base = member.base else { return nil }
            return path(base).map { $0 + [plain(member.declName.baseName)] }
        }

        static func components(_ type: TypeSyntax) -> [Swift.String]? {
            if let node = type.as(IdentifierTypeSyntax.self) { return [plain(node.name)] }
            guard let member = type.as(MemberTypeSyntax.self) else { return nil }
            return components(member.baseType).map { $0 + [plain(member.name)] }
        }

        static func plain(_ token: TokenSyntax) -> Swift.String { token.text.filter { $0 != "`" } }

        static func bare(_ expression: ExprSyntax) -> ExprSyntax {
            if let node = expression.as(UnsafeExprSyntax.self) { return bare(node.expression) }
            if let node = expression.as(ConsumeExprSyntax.self) { return bare(node.expression) }
            if let node = expression.as(CopyExprSyntax.self) { return bare(node.expression) }
            return expression
        }

        static func stores(_ statements: CodeBlockItemListSyntax, taking parameters: FunctionParameterListSyntax) -> Swift.Bool {
            let names = Swift.Set(parameters.map(name))
            var isRenamed = false
            var isPart = false
            var roots: [Swift.String] = []
            for item in statements {
                guard case .expr(let expression) = item.item, let sequence = bare(expression).as(SequenceExprSyntax.self),
                    case let elements = Swift.Array(sequence.elements), elements.count == 3, elements[1].is(AssignmentExprSyntax.self),
                    let target = bare(elements[0]).as(MemberAccessExprSyntax.self), target.base?.trimmedDescription == "self",
                    let value = given(elements[2]), names.contains(value.root)
                else { return false }
                if plain(target.declName.baseName) != value.name { isRenamed = true }
                if !bare(elements[2]).is(DeclReferenceExprSyntax.self) { isPart = true }
                roots.append(value.root)
            }
            guard isRenamed else { return true }
            if isPart, Swift.Set(roots).count != roots.count { return false }
            return isDistinct(parameters)
        }

        static func sets(_ statements: CodeBlockItemListSyntax, taking parameters: FunctionParameterListSyntax, called method: Swift.String) -> Swift.Bool {
            let names = Swift.Set(parameters.map(name))
            var passed: [Swift.String] = []
            var targets: Swift.Set<Swift.String> = []
            for item in statements {
                guard let assignment = assignment(item), let target = assignment.property, let value = reference(assignment.value, among: names),
                    target == value || parameters.count == 1 && target == method, targets.insert(target).inserted
                else { return false }
                passed.append(value)
            }
            return passed.count == names.count && Swift.Set(passed) == names
        }

        static func wraps(_ statements: CodeBlockItemListSyntax, taking parameters: FunctionParameterListSyntax) -> Swift.Bool {
            guard parameters.count == 1, let parameter = parameters.first, parameter.firstName.text == "arrayLiteral", parameter.ellipsis != nil,
                statements.count == 1, let assignment = statements.first.flatMap(assignment)
            else { return false }
            return holds(assignment.value, name(parameter))
        }

        static func holds(_ expression: ExprSyntax, _ elements: Swift.String) -> Swift.Bool {
            if reference(expression, among: [elements]) != nil { return true }
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, call.arguments.count == 1,
                let argument = call.arguments.first, argument.label == nil
            else { return false }
            let value = bare(argument.expression)
            if ["Set", "Array", "Swift.Set", "Swift.Array"].contains(call.calledExpression.trimmedDescription) {
                return reference(value, among: [elements]) != nil
            }
            guard let member = call.calledExpression.as(MemberAccessExprSyntax.self), member.base == nil, member.declName.baseName.text != "init"
            else { return false }
            return holds(value, elements)
        }

        static func assignment(_ item: CodeBlockItemSyntax) -> (property: Swift.String?, value: ExprSyntax)? {
            guard case .expr(let expression) = item.item, let sequence = bare(expression).as(SequenceExprSyntax.self),
                case let elements = Swift.Array(sequence.elements), elements.count == 3, elements[1].is(AssignmentExprSyntax.self)
            else { return nil }
            if elements[0].trimmedDescription == "self" { return (nil, bare(elements[2])) }
            guard let target = bare(elements[0]).as(MemberAccessExprSyntax.self), target.base?.trimmedDescription == "self" else { return nil }
            return (plain(target.declName.baseName), bare(elements[2]))
        }

        static func name(_ parameter: FunctionParameterSyntax) -> Swift.String { plain(parameter.secondName ?? parameter.firstName) }

        static func isDistinct(_ parameters: FunctionParameterListSyntax) -> Swift.Bool {
            Swift.Set(parameters.map(taken)).count == parameters.count
        }

        static func given(_ expression: ExprSyntax) -> (root: Swift.String, name: Swift.String)? {
            let value = bare(expression)
            if let node = value.as(DeclReferenceExprSyntax.self) {
                guard node.argumentNames == nil, !isType(value) else { return nil }
                return (plain(node.baseName), plain(node.baseName))
            }
            if let node = value.as(MemberAccessExprSyntax.self) {
                guard node.declName.argumentNames == nil, !isType(value), let base = node.base, let found = given(base) else { return nil }
                return (found.root, plain(node.declName.baseName))
            }
            guard let call = value.as(FunctionCallExprSyntax.self), ["String", "Swift.String"].contains(call.calledExpression.trimmedDescription),
                call.trailingClosure == nil, call.arguments.count == 1, let argument = call.arguments.first, argument.label == nil
            else { return nil }
            return given(argument.expression)
        }

        static func handsOver(_ expression: ExprSyntax, taking parameters: FunctionParameterListSyntax) -> Swift.Bool {
            guard parameters.count <= 1, let value = given(expression) else { return false }
            guard let parameter = parameters.first else { return true }
            return value.root == name(parameter)
        }

        static func makes(_ expression: ExprSyntax, taking parameters: FunctionParameterListSyntax, in node: FunctionDeclSyntax) -> Swift.Bool {
            guard !parameters.isEmpty, let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil,
                call.additionalTrailingClosures.isEmpty, let built = built(call.calledExpression),
                let result = node.signature.returnClause.flatMap({ components($0.type) })
            else { return false }
            let own = enclosing(Syntax(node))
            guard [built, result].allSatisfy({ $0 == ["Self"] || own.reversed().starts(with: $0.reversed()) }), !result.isEmpty else { return false }
            let names = Swift.Set(parameters.map(name))
            var passed: [Swift.String] = []
            var isRenamed = false
            for argument in call.arguments {
                if let value = given(argument.expression), names.contains(value.root) {
                    passed.append(value.root)
                    if argument.label.map(plain) != value.name { isRenamed = true }
                } else if !isConstant(bare(argument.expression)) {
                    return false
                }
            }
            guard passed.count == names.count, Swift.Set(passed) == names else { return false }
            return !isRenamed || isDistinct(parameters)
        }

        static func enclosing(_ node: Syntax) -> [Swift.String] {
            guard let parent = node.parent else { return [] }
            if let node = parent.as(ExtensionDeclSyntax.self) { return components(node.extendedType) ?? [] }
            let name =
                parent.as(StructDeclSyntax.self)?.name ?? parent.as(EnumDeclSyntax.self)?.name ?? parent.as(ClassDeclSyntax.self)?.name
                ?? parent.as(ActorDeclSyntax.self)?.name
            return enclosing(parent) + (name.map { [plain($0)] } ?? [])
        }

        static func taken(_ parameter: FunctionParameterSyntax) -> Swift.String {
            let type = parameter.type.as(AttributedTypeSyntax.self)?.baseType ?? parameter.type
            return type.trimmedDescription + (parameter.ellipsis?.text ?? "")
        }

        static func handed(_ expression: ExprSyntax) -> [Swift.String]? {
            guard let member = expression.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "self", let base = member.base,
                isType(base), let path = path(base), path != ["Self"]
            else { return nil }
            return path
        }

        static func isBothTruths(_ expression: ExprSyntax) -> Swift.Bool {
            guard let array = expression.as(ArrayExprSyntax.self), array.elements.count == 2 else { return false }
            return Swift.Set(array.elements.compactMap { $0.expression.as(BooleanLiteralExprSyntax.self)?.literal.text }).count == 2
        }

        static func alias(_ expression: ExprSyntax, typed type: TypeSyntax?, in own: [Swift.String]) -> Swift.String? {
            var named = expression
            var declared = type
            if let array = expression.as(ArrayExprSyntax.self) {
                guard array.elements.count == 1, let only = array.elements.first else { return nil }
                if let type {
                    guard let held = element(type) else { return nil }
                    declared = held
                }
                named = only.expression
            }
            if let node = named.as(DeclReferenceExprSyntax.self) { return node.argumentNames == nil ? plain(node.baseName) : nil }
            guard let member = named.as(MemberAccessExprSyntax.self), member.declName.argumentNames == nil else { return nil }
            if let base = member.base {
                guard let path = path(base), isOwn(path, in: own) else { return nil }
            } else {
                guard let path = declared.flatMap(components), isOwn(path, in: own) else { return nil }
            }
            return plain(member.declName.baseName)
        }

        static func element(_ type: TypeSyntax) -> TypeSyntax? {
            if let node = type.as(ArrayTypeSyntax.self) { return node.element }
            guard let node = type.as(IdentifierTypeSyntax.self), ["Array", "Set"].contains(node.name.text),
                let arguments = node.genericArgumentClause?.arguments, arguments.count == 1
            else { return nil }
            return arguments.first?.argument.as(TypeSyntax.self)
        }

        static func isList(_ expression: ExprSyntax) -> Swift.Bool {
            guard let array = expression.as(ArrayExprSyntax.self), isConstant(expression) else { return false }
            let values = array.elements.map { element in
                element.expression.as(MemberAccessExprSyntax.self).map { plain($0.declName.baseName) } ?? element.expression.trimmedDescription
            }
            return Swift.Set(values).count == values.count
        }

        static func keeping(_ statements: CodeBlockItemListSyntax, taking parameters: FunctionParameterListSyntax) -> Fleet.Required.Keeping? {
            guard parameters.count == 1, let parameter = parameters.first, statements.count == 1,
                case .expr(let expression) = statements.first?.item
            else { return nil }
            let given = name(parameter)
            let isGiven = { (value: ExprSyntax) in bare(value).as(DeclReferenceExprSyntax.self).map { plain($0.baseName) } == given }
            if let call = bare(expression).as(FunctionCallExprSyntax.self) {
                guard call.calledExpression.trimmedDescription == "self.init", call.trailingClosure == nil, call.arguments.count == 1,
                    let argument = call.arguments.first, isGiven(argument.expression)
                else { return nil }
                return .handover(to: "init(\(argument.label?.text ?? "_"):)", taking: taken(parameter))
            }
            guard let sequence = bare(expression).as(SequenceExprSyntax.self), case let elements = Swift.Array(sequence.elements), elements.count == 3,
                elements[1].is(AssignmentExprSyntax.self), let target = bare(elements[0]).as(MemberAccessExprSyntax.self),
                target.base?.trimmedDescription == "self", plain(target.declName.baseName) == "rawValue", isGiven(elements[2])
            else { return nil }
            return .storage(taken(parameter))
        }

        static func isBare(_ expression: ExprSyntax) -> Swift.Bool {
            guard let call = expression.as(FunctionCallExprSyntax.self) else { return false }
            return call.arguments.isEmpty && call.trailingClosure == nil && isConstant(expression)
        }

        static func restatement(_ expression: ExprSyntax, of name: Swift.String) -> Fleet.Required.Restatement? {
            if member(expression) == name { return .declaration }
            let arguments = constructed(expression)
            if let arguments, arguments.allSatisfy({ $0.label != nil && $0.expression.is(BooleanLiteralExprSyntax.self) }) { return .declaration }
            let value = arguments.flatMap { $0.count == 1 ? $0.first?.expression : nil } ?? expression
            if let text = value.as(StringLiteralExprSyntax.self)?.representedLiteralValue {
                return text == name || text.isEmpty && name == "empty" ? .declaration : nil
            }
            if name == "empty", value.as(ArrayExprSyntax.self)?.elements.isEmpty == true { return .declaration }
            let number = value.as(PrefixOperatorExprSyntax.self)?.expression ?? value
            let digits = number.as(IntegerLiteralExprSyntax.self)?.literal.text ?? number.as(FloatLiteralExprSyntax.self)?.literal.text
            if let digits, ["zero", "none"].contains(name), ["0", "0.0"].contains(digits) { return .declaration }
            return digits != nil || number.is(BooleanLiteralExprSyntax.self) || member(value) != nil ? .choice : nil
        }

        static func restatement(storing statements: CodeBlockItemListSyntax) -> Fleet.Required.Restatement? {
            guard statements.count == 1, case .expr(let expression) = statements.first?.item else { return nil }
            var value = bare(expression)
            if value.as(FunctionCallExprSyntax.self)?.calledExpression.trimmedDescription != "self.init" {
                guard let sequence = value.as(SequenceExprSyntax.self), case let elements = Swift.Array(sequence.elements), elements.count == 3,
                    elements[1].is(AssignmentExprSyntax.self),
                    bare(elements[0]).as(MemberAccessExprSyntax.self)?.base?.trimmedDescription == "self" || elements[0].trimmedDescription == "self"
                else { return nil }
                value = bare(elements[2])
            }
            if isEmpty(value) { return .declaration }
            if let call = value.as(FunctionCallExprSyntax.self) {
                let isSelf = call.calledExpression.trimmedDescription == "self.init"
                guard call.trailingClosure == nil, isSelf || member(call.calledExpression) != nil || isType(call.calledExpression),
                    !call.arguments.isEmpty
                else { return nil }
                if call.arguments.allSatisfy({ $0.expression.is(BooleanLiteralExprSyntax.self) }) { return .declaration }
                guard call.arguments.count == 1, let argument = call.arguments.first?.expression else { return nil }
                value = argument
            }
            let number = value.as(PrefixOperatorExprSyntax.self)?.expression ?? value
            let isChosen = number.is(IntegerLiteralExprSyntax.self) || number.is(FloatLiteralExprSyntax.self) || number.is(BooleanLiteralExprSyntax.self)
            return isChosen || member(value) != nil ? .choice : nil
        }

        static func member(_ expression: ExprSyntax) -> Swift.String? {
            var named = expression
            if let call = expression.as(FunctionCallExprSyntax.self) {
                guard call.arguments.isEmpty, call.trailingClosure == nil else { return nil }
                named = call.calledExpression
            }
            guard let access = named.as(MemberAccessExprSyntax.self), access.base.map(isType) ?? true else { return nil }
            return plain(access.declName.baseName)
        }

        static func isEmpty(_ expression: ExprSyntax) -> Swift.Bool {
            if expression.is(NilLiteralExprSyntax.self) { return true }
            if expression.as(StringLiteralExprSyntax.self)?.representedLiteralValue?.isEmpty == true { return true }
            if expression.as(ArrayExprSyntax.self)?.elements.isEmpty == true { return true }
            if case .colon = expression.as(DictionaryExprSyntax.self)?.content { return true }
            return false
        }

        static func constructed(_ expression: ExprSyntax) -> LabeledExprListSyntax? {
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, !call.arguments.isEmpty,
                isType(call.calledExpression) || call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "init"
            else { return nil }
            return call.arguments
        }

        static func isLiteral(_ expression: ExprSyntax) -> Swift.Bool {
            if isScalar(expression) { return true }
            guard let call = expression.as(FunctionCallExprSyntax.self), call.trailingClosure == nil, call.arguments.count == 1,
                let argument = call.arguments.first, isScalar(argument.expression)
            else { return false }
            guard let member = call.calledExpression.as(MemberAccessExprSyntax.self) else { return isType(call.calledExpression) }
            return member.base == nil || member.declName.baseName.text == "init" || isType(call.calledExpression)
        }

        static func isScalar(_ expression: ExprSyntax) -> Swift.Bool {
            if let node = expression.as(PrefixOperatorExprSyntax.self) { return isScalar(node.expression) }
            switch expression.as(ExprSyntaxEnum.self) {
            case .integerLiteralExpr, .floatLiteralExpr, .booleanLiteralExpr, .nilLiteralExpr, .stringLiteralExpr, .simpleStringLiteralExpr:
                return isConstant(expression)

            default: return false
            }
        }

        static func isConstant(_ expression: ExprSyntax) -> Swift.Bool {
            switch expression.as(ExprSyntaxEnum.self) {
            case .integerLiteralExpr, .floatLiteralExpr, .booleanLiteralExpr, .nilLiteralExpr, .stringLiteralExpr, .simpleStringLiteralExpr:
                return !expression.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .leftParen }

            case .prefixOperatorExpr(let node): return isConstant(node.expression)
            case .arrayExpr(let node): return node.elements.allSatisfy { isConstant($0.expression) }

            case .dictionaryExpr(let node):
                guard case .elements(let elements) = node.content else { return true }
                return elements.allSatisfy { isConstant($0.key) && isConstant($0.value) }

            case .tupleExpr(let node): return node.elements.allSatisfy { isConstant($0.expression) }
            case .memberAccessExpr(let node): return node.base.map { isType($0) } ?? true

            case .functionCallExpr(let node):
                guard node.trailingClosure == nil, node.arguments.allSatisfy({ isConstant($0.expression) }) else { return false }
                return isType(node.calledExpression) || node.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "init"

            case .sequenceExpr(let node):
                let elements = Swift.Array(node.elements)
                return elements.count == 3 && elements[1].is(UnresolvedAsExprSyntax.self) && isConstant(elements[0])

            default: return false
            }
        }

        static func isType(_ expression: ExprSyntax) -> Swift.Bool {
            if let node = expression.as(GenericSpecializationExprSyntax.self) { return isType(node.expression) }
            let name = expression.as(MemberAccessExprSyntax.self)?.declName.baseName ?? expression.as(DeclReferenceExprSyntax.self)?.baseName
            guard let first = name?.text.first(where: { $0 != "`" }) else { return false }
            return first.isUppercase || first.isNumber
        }
    }
#endif
