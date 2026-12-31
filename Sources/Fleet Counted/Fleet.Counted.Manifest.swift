#if Command
    internal import Tagged
    package import Git
    package import Package
    package import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Counted {
        package struct Manifest: Sendable, Hashable {
            package let text: Swift.String

            package init(_ text: Swift.String) {
                self.text = text
            }
        }
    }

    extension Fleet.Counted.Manifest {
        package var name: Swift.String? {
            let package = Self.calls(in: Parser.parse(source: text)).first { $0.calledExpression.trimmedDescription == "Package" }
            return package.flatMap { Self.argument($0, "name") }.flatMap(Self.literal)
        }

        package var traits: [Swift.String] {
            let package = Self.calls(in: Parser.parse(source: text)).first { $0.calledExpression.trimmedDescription == "Package" }
            guard let list = package.flatMap({ Self.argument($0, "traits") })?.as(ArrayExprSyntax.self) else { return [] }
            var names: [Swift.String] = []
            for element in list.elements {
                let name: Swift.String? =
                    if let call = element.expression.as(FunctionCallExprSyntax.self), Self.member(call) == "trait" {
                        Self.argument(call, "name").flatMap(Self.literal)
                    } else {
                        Self.literal(element.expression)
                    }
                if let name, name != "default", !names.contains(name) { names.append(name) }
            }
            return names
        }

        package func canSet(_ flag: Swift.String) -> Swift.Bool { flag == "SWIFT_PACKAGE" || text.contains(flag) }

        package var tests: [Swift.String] {
            Self.calls(in: Parser.parse(source: text)).filter { Self.member($0) == "testTarget" }.compactMap { Self.argument($0, "name").flatMap(Self.literal) }
        }

        package var locations: [Swift.String: Swift.String] {
            var locations: [Swift.String: Swift.String] = [:]
            for call in Self.calls(in: Parser.parse(source: text)) where Self.member(call) == "package" {
                guard let url = Self.argument(call, "url").flatMap(Self.literal) else { continue }
                locations[Fleet.Counted.Scratch.identity(of: url)] = url
            }
            return locations
        }

        package var support: [Swift.String] {
            var products: [Swift.String] = []
            for call in Self.calls(in: Parser.parse(source: text)) where Self.member(call) == "library" {
                guard let product = Self.argument(call, "name").flatMap(Self.literal),
                    let targets = Self.argument(call, "targets")?.as(ArrayExprSyntax.self),
                    targets.elements.contains(where: { Self.literal($0.expression)?.hasSuffix("Test Support") == true }),
                    !products.contains(product)
                else { continue }
                products.append(product)
            }
            return products
        }

        package var supporting: [(target: Swift.String, path: Git.Path)] {
            let calls = Self.calls(in: Parser.parse(source: text))
            let targets = calls.filter { Self.member($0) == "library" }.flatMap { call in
                Self.argument(call, "targets")?.as(ArrayExprSyntax.self)?.elements.compactMap { Self.literal($0.expression) } ?? []
            }
            let declarations = Dictionary(
                calls.compactMap { call in
                    Self.isTarget(call) ? Self.argument(call, "name").flatMap(Self.literal).map { ($0, call) } : nil
                },
                uniquingKeysWith: { first, _ in first }
            )
            var seen: Swift.Set<Swift.String> = []
            return targets.filter { $0.hasSuffix("Test Support") && seen.insert($0).inserted }.compactMap { name in
                let path = declarations[name].flatMap { Self.argument($0, "path") }.flatMap(Self.literal)
                return Git.Path(rawValue: Self.trimmed(path ?? "Sources/\(name)")).map { (name, $0) }
            }
        }

        package var libraries: [Fleet.Counted.Manifest.Library] {
            let tree = Parser.parse(source: text)
            let calls = Self.calls(in: tree)
            let shared = Self.shared(in: tree)
            let variables = Self.variables(in: tree)
            var named: Swift.Set<Swift.String> = []
            var libraries: [Fleet.Counted.Manifest.Library] = []
            let declared = calls.filter { Self.member($0) == "library" }
            for call in declared.filter({ !Self.isDynamic($0) }) + declared.filter(Self.isDynamic) {
                guard let product = Self.argument(call, "name").flatMap(Self.literal),
                    let targets = Self.argument(call, "targets")?.as(ArrayExprSyntax.self)
                else { continue }
                for element in targets.elements {
                    guard let name = Self.literal(element.expression), !name.hasSuffix("Test Support"), named.insert(name).inserted,
                        let library = Self.library(
                            name,
                            product: .init(_unchecked: product),
                            shared: shared,
                            variables: variables,
                            dynamic: Self.isDynamic(call),
                            calls: calls
                        )
                    else { continue }
                    libraries.append(library)
                }
            }
            return libraries
        }

        package func tested(_ name: Swift.String, through product: Package::Package.Product.Name) -> Fleet.Counted.Manifest.Library? {
            let tree = Parser.parse(source: text)
            let call = Self.calls(in: tree).first { Self.member($0) == "testTarget" && Self.argument($0, "name").flatMap(Self.literal) == name }
            guard let call, let path = Git.Path(rawValue: Self.trimmed(Self.argument(call, "path").flatMap(Self.literal) ?? "Tests/\(name)")) else { return nil }
            let stated = Self.argument(call, "swiftSettings").map { Syntax($0) }
            let variables = Self.variables(in: tree)
            let own = stated.map { Self.settings(in: $0) + Self.names(in: $0).flatMap { variables[$0] ?? [] } } ?? []
            var settings: [Swift.String] = []
            for setting in Self.shared(in: tree) + own + traits.map({ ".define(\"\($0)\")" }) where !settings.contains(setting) { settings.append(setting) }
            return .init(product: product, target: name, path: path, settings: settings, isTest: true)
        }

        package func libraries(exporting modules: [Swift.String], of product: Package::Package.Product.Name) -> [Fleet.Counted.Manifest.Library] {
            let tree = Parser.parse(source: text)
            let calls = Self.calls(in: tree)
            let dynamic = calls.contains {
                Self.member($0) == "library" && Self.argument($0, "name").flatMap(Self.literal) == "\(product)" && Self.isDynamic($0)
            }
            let shared = Self.shared(in: tree)
            let variables = Self.variables(in: tree)
            return calls.filter(Self.isTarget).compactMap { call in
                guard let name = Self.argument(call, "name").flatMap(Self.literal), !name.hasSuffix("Test Support"),
                    modules.contains(Package::Package.Module(of: name).name)
                else { return nil }
                return Self.library(name, product: product, shared: shared, variables: variables, dynamic: dynamic, calls: calls)
            }
        }

        private static func shared(in tree: SourceFileSyntax) -> [Swift.String] {
            tree.statements.flatMap { statement -> [Swift.String] in
                guard let loop = statement.item.as(ForStmtSyntax.self), loop.sequence.trimmedDescription == "package.targets"
                else { return [] }
                return Self.settings(in: Syntax(loop.body))
            }
        }

        private static func variables(in tree: SourceFileSyntax) -> [Swift.String: [Swift.String]] {
            var variables: [Swift.String: [Swift.String]] = [:]
            for statement in tree.statements {
                let name =
                    if let declaration = statement.item.as(VariableDeclSyntax.self) {
                        declaration.bindings.first?.pattern.trimmedDescription
                    } else {
                        statement.item.firstToken(viewMode: .sourceAccurate)?.text
                    }
                if let name { variables[name, default: []] += Self.settings(in: Syntax(statement)) }
            }
            return variables
        }

        private static func names(in node: Syntax) -> [Swift.String] {
            node.tokens(viewMode: .sourceAccurate).compactMap { token in
                token.parent?.is(DeclReferenceExprSyntax.self) == true ? token.text : nil
            }
        }

        private static func library(
            _ name: Swift.String,
            product: Package::Package.Product.Name,
            shared: [Swift.String],
            variables: [Swift.String: [Swift.String]],
            dynamic: Swift.Bool,
            calls: [FunctionCallExprSyntax]
        ) -> Fleet.Counted.Manifest.Library? {
            let declaration = calls.first { isTarget($0) && argument($0, "name").flatMap(literal) == name }
            let path = declaration.flatMap { argument($0, "path") }.flatMap(literal)
            let stated = declaration.flatMap { argument($0, "swiftSettings") }.map { Syntax($0) }
            let own = stated.map { Self.settings(in: $0) + Self.names(in: $0).flatMap { variables[$0] ?? [] } } ?? []
            var settings: [Swift.String] = []
            for setting in shared + own where !settings.contains(setting) { settings.append(setting) }
            guard let location = Git.Path(rawValue: trimmed(path ?? "Sources/\(name)")) else { return nil }
            let excluded = declaration.flatMap { argument($0, "exclude") }?.as(ArrayExprSyntax.self)?.elements.compactMap { literal($0.expression) } ?? []
            return .init(product: product, target: name, path: location, settings: settings, dynamic: dynamic, excluded: excluded.map(trimmed))
        }

        static func isTarget(_ call: FunctionCallExprSyntax) -> Swift.Bool {
            guard member(call) == "target" else { return false }
            var outer = call.parent
            while let node = outer {
                if node.as(LabeledExprSyntax.self)?.label?.text == "dependencies" { return false }
                outer = node.parent
            }
            return true
        }

        static func isDynamic(_ library: FunctionCallExprSyntax) -> Swift.Bool {
            argument(library, "type")?.trimmedDescription == ".dynamic"
        }

        static func trimmed(_ text: Swift.String) -> Swift.String {
            var text = Swift.Substring(text)
            while text.hasPrefix("./") { text = text.dropFirst(2) }
            while text.hasSuffix("/") { text = text.dropLast() }
            return Swift.String(text)
        }

        static func settings(in node: Syntax) -> [Swift.String] {
            let settings = Settings(viewMode: .sourceAccurate)
            settings.walk(node)
            return settings.found
        }

        static func untraited(_ setting: FunctionCallExprSyntax) -> Swift.String {
            let arguments = setting.arguments.compactMap { argument -> Swift.String? in
                guard let condition = argument.expression.as(FunctionCallExprSyntax.self), member(condition) == "when" else {
                    return argument.with(\.trailingComma, nil).trimmedDescription
                }
                let kept = condition.arguments.filter { $0.label?.text != "traits" }
                guard !kept.isEmpty else { return nil }
                return ".when(\(kept.map { $0.with(\.trailingComma, nil).trimmedDescription }.joined(separator: ", ")))"
            }
            return "\(setting.calledExpression.trimmedDescription)(\(arguments.joined(separator: ", ")))"
        }

        static let kept: Swift.Set<Swift.String> = [
            "enableUpcomingFeature", "enableExperimentalFeature", "define", "defaultIsolation",
            "interoperabilityMode", "swiftLanguageMode",
        ]

        static let left: Swift.Set<Swift.String> = ["\"MemberImportVisibility\""]

        static func isConstant(_ expression: ExprSyntax) -> Swift.Bool {
            if let text = expression.as(StringLiteralExprSyntax.self) { return text.segments.allSatisfy { $0.is(StringSegmentSyntax.self) } }
            if let access = expression.as(MemberAccessExprSyntax.self) {
                return access.base.map { $0.is(DeclReferenceExprSyntax.self) || isConstant($0) } != false
            }
            if let array = expression.as(ArrayExprSyntax.self) { return array.elements.allSatisfy { isConstant($0.expression) } }
            if let call = expression.as(FunctionCallExprSyntax.self) {
                return call.calledExpression.is(MemberAccessExprSyntax.self) && call.arguments.allSatisfy { isConstant($0.expression) }
            }
            return false
        }

        static func calls(in tree: SourceFileSyntax) -> [FunctionCallExprSyntax] {
            let calls = Calls(unset: .init(tree))
            calls.walk(tree)
            return calls.found
        }

        static func member(_ call: FunctionCallExprSyntax) -> Swift.String? {
            guard let access = call.calledExpression.as(MemberAccessExprSyntax.self), access.base == nil else { return nil }
            return access.declName.baseName.text
        }

        static func argument(_ call: FunctionCallExprSyntax, _ label: Swift.String) -> ExprSyntax? {
            call.arguments.first { $0.label?.text == label }?.expression
        }

        static func literal(_ expression: ExprSyntax) -> Swift.String? {
            guard let literal = expression.as(StringLiteralExprSyntax.self), literal.segments.count == 1,
                let segment = literal.segments.first?.as(StringSegmentSyntax.self)
            else { return nil }
            return segment.content.text
        }
    }

    private final class Settings: SyntaxVisitor {
        var found: [Swift.String] = []

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            guard let name = Fleet.Counted.Manifest.member(node), Fleet.Counted.Manifest.kept.contains(name),
                node.arguments.allSatisfy({ Fleet.Counted.Manifest.isConstant($0.expression) }),
                !Fleet.Counted.Manifest.left.contains(node.arguments.first?.expression.trimmedDescription ?? "")
            else { return .visitChildren }
            let setting = Fleet.Counted.Manifest.untraited(node)
            if !found.contains(setting) { found.append(setting) }
            return .skipChildren
        }
    }

    private final class Calls: SyntaxVisitor {
        var found: [FunctionCallExprSyntax] = []
        let unset: Fleet.Counted.Manifest.Unset

        init(unset: Fleet.Counted.Manifest.Unset) {
            self.unset = unset
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
            guard let holds = unset.holds(node.conditions) else { return .visitChildren }
            if holds {
                walk(node.body)
            } else if let other = node.elseBody {
                walk(other)
            }
            return .skipChildren
        }

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            found.append(node)
            return .visitChildren
        }
    }
#endif
