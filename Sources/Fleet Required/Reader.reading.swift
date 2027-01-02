#if Command
    internal import Fleet
    import SwiftSyntax

    extension Reader {
        static func reading(_ statements: CodeBlockItemListSyntax, called property: Swift.String) -> Fleet.Required.Reading? {
            if let subject = tested(statements, called: property), isHeld(subject) { return .test }
            guard let (subject, branches) = switched(statements) ?? guarded(statements) ?? conditional(statements), isHeld(subject),
                branches.contains(where: { $0.position != nil })
            else { return nil }
            if subject.trimmedDescription == "self" { return .value(of: nil, branches: branches) }
            let name = subject.as(MemberAccessExprSyntax.self)?.declName.baseName ?? subject.as(DeclReferenceExprSyntax.self)?.baseName
            return name.map { .value(of: plain($0), branches: branches) }
        }

        static func isHeld(_ subject: ExprSyntax) -> Swift.Bool {
            subject.trimmedDescription == "self" || isStored(subject)
        }

        static func switchExpression(_ item: CodeBlockItemSyntax) -> SwitchExprSyntax? {
            switch item.item {
            case .expr(let expression): bare(expression).as(SwitchExprSyntax.self)

            case .stmt(let statement):
                statement.as(ExpressionStmtSyntax.self)?.expression.as(SwitchExprSyntax.self)
                    ?? statement.as(ReturnStmtSyntax.self)?.expression.map(bare)?.as(SwitchExprSyntax.self)

            case .decl: nil
            }
        }

        static func ifExpression(_ item: CodeBlockItemSyntax) -> IfExprSyntax? {
            switch item.item {
            case .expr(let expression): bare(expression).as(IfExprSyntax.self)

            case .stmt(let statement):
                statement.as(ExpressionStmtSyntax.self)?.expression.as(IfExprSyntax.self)
                    ?? statement.as(ReturnStmtSyntax.self)?.expression.map(bare)?.as(IfExprSyntax.self)

            case .decl: nil
            }
        }

        static func matched(_ conditions: ConditionElementListSyntax) -> (subject: ExprSyntax, pattern: Pattern)? {
            guard conditions.count == 1, case .matchingPattern(let condition) = conditions.first?.condition,
                let found = Pattern(condition.pattern)
            else { return nil }
            return (bare(condition.initializer.value), found)
        }

        static func branch(_ pattern: Pattern, returning value: ExprSyntax) -> Fleet.Required.Reading.Branch? {
            if value.is(NilLiteralExprSyntax.self) { return .init(name: pattern.name, position: nil, count: pattern.count) }
            guard let returned = value.as(DeclReferenceExprSyntax.self), returned.argumentNames == nil,
                let position = pattern.bound[plain(returned.baseName)]
            else { return nil }
            return .init(name: pattern.name, position: position, count: pattern.count)
        }

        static func switched(_ statements: CodeBlockItemListSyntax) -> (ExprSyntax, [Fleet.Required.Reading.Branch])? {
            guard statements.count == 1, let node = statements.first.flatMap(switchExpression) else { return nil }
            var branches: [Fleet.Required.Reading.Branch] = []
            for element in node.cases {
                guard case .switchCase(let entry) = element, let value = only(entry.statements) else { return nil }
                guard case .case(let label) = entry.label else {
                    guard value.is(NilLiteralExprSyntax.self) else { return nil }
                    continue
                }
                for item in label.caseItems {
                    guard item.whereClause == nil, let found = Pattern(item.pattern), let made = branch(found, returning: value) else { return nil }
                    branches.append(made)
                }
            }
            return (bare(node.subject), branches)
        }

        static func guarded(_ statements: CodeBlockItemListSyntax) -> (ExprSyntax, [Fleet.Required.Reading.Branch])? {
            guard statements.count == 2, let first = statements.first, let last = statements.last,
                case .stmt(let statement) = first.item, let check = statement.as(GuardStmtSyntax.self),
                let (subject, pattern) = matched(check.conditions),
                only(check.body.statements)?.is(NilLiteralExprSyntax.self) == true,
                let value = only(CodeBlockItemListSyntax([last])), !value.is(NilLiteralExprSyntax.self),
                let made = branch(pattern, returning: value)
            else { return nil }
            return (subject, [made])
        }

        static func conditional(_ statements: CodeBlockItemListSyntax) -> (ExprSyntax, [Fleet.Required.Reading.Branch])? {
            guard let parts = alternatives(statements), let (subject, pattern) = matched(parts.conditions),
                parts.otherwise.is(NilLiteralExprSyntax.self), !parts.value.is(NilLiteralExprSyntax.self),
                let made = branch(pattern, returning: parts.value)
            else { return nil }
            return (subject, [made])
        }

        static func alternatives(
            _ statements: CodeBlockItemListSyntax
        ) -> (conditions: ConditionElementListSyntax, value: ExprSyntax, otherwise: ExprSyntax)? {
            guard let first = statements.first, let node = ifExpression(first), let value = only(node.body.statements) else { return nil }
            if statements.count == 2, node.elseBody == nil, let last = statements.last,
                let otherwise = only(CodeBlockItemListSyntax([last]))
            {
                return (node.conditions, value, otherwise)
            }
            guard statements.count == 1, case .codeBlock(let block) = node.elseBody, let otherwise = only(block.statements) else { return nil }
            return (node.conditions, value, otherwise)
        }

        static func tested(_ statements: CodeBlockItemListSyntax, called property: Swift.String) -> ExprSyntax? {
            let says = { (name: Swift.String) in property.lowercased() == "is" + name.lowercased() }
            if let parts = alternatives(statements), let (subject, pattern) = matched(parts.conditions) {
                return says(pattern.name) && truth(parts.value) == true && truth(parts.otherwise) == false ? subject : nil
            }
            if statements.count == 2, let first = statements.first, let last = statements.last,
                case .stmt(let statement) = first.item, let check = statement.as(GuardStmtSyntax.self),
                let (subject, pattern) = matched(check.conditions)
            {
                return says(pattern.name) && only(check.body.statements).flatMap(truth) == false
                    && only(CodeBlockItemListSyntax([last])).flatMap(truth) == true ? subject : nil
            }
            guard statements.count == 1, let node = statements.first.flatMap(switchExpression) else { return nil }
            var isNamed = false
            for element in node.cases {
                guard case .switchCase(let entry) = element, let value = only(entry.statements).flatMap(truth) else { return nil }
                guard case .case(let label) = entry.label else {
                    guard !value else { return nil }
                    continue
                }
                for item in label.caseItems {
                    guard item.whereClause == nil, let found = Pattern(item.pattern), says(found.name) == value else { return nil }
                    if value { isNamed = true }
                }
            }
            return isNamed ? bare(node.subject) : nil
        }

        static func truth(_ expression: ExprSyntax) -> Swift.Bool? {
            expression.as(BooleanLiteralExprSyntax.self).map { $0.literal.tokenKind == .keyword(.true) }
        }
    }
#endif
