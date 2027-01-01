#if Command
    internal import Tagged
    package import Git
    package import Package
    internal import Package_Manager_Syntax
    package import Fleet
    import Benchmark
    import Benchmark_Suite
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Counted {
        package struct Manifest: Sendable, Hashable {
            package let text: Swift.String
            private let written: Swift.String

            package init(_ text: Swift.String, written: Swift.String? = nil) {
                self.text = text
                self.written = written ?? text
            }

            package init?(evaluated dump: Swift.String, written: Swift.String) {
                guard let evaluated = Evaluated(dump) else { return nil }
                self.init(evaluated.text, written: written)
            }
        }
    }

    extension Fleet.Counted.Manifest {
        typealias Call = Package::Package.Manifest.Call

        package var name: Swift.String? {
            let package = Self.calls(in: Parser.parse(source: text)).first(where: \.isPackage)
            return package?.text("name")
        }

        package var traits: [Swift.String] {
            let package = Self.calls(in: Parser.parse(source: text)).first(where: \.isPackage)
            guard let list = package?.elements("traits") else { return [] }
            var names: [Swift.String] = []
            for element in list {
                let call = Call(element)
                let name = call?.implicitFactory == "trait" ? call?.text("name") : Call.text(element)
                if let name, name != "default", !names.contains(name) { names.append(name) }
            }
            return names
        }

        package func canSet(_ flag: Swift.String) -> Swift.Bool { flag == "SWIFT_PACKAGE" || written.contains(flag) }

        package var tests: [Swift.String] {
            Self.calls(in: Parser.parse(source: text)).filter { $0.implicitFactory == "testTarget" }.compactMap { $0.text("name") }
        }

        package var locations: [Swift.String: Swift.String] {
            var locations: [Swift.String: Swift.String] = [:]
            for call in Self.calls(in: Parser.parse(source: text)) where call.implicitFactory == "package" {
                guard let url = call.text("url") else { continue }
                locations[Benchmark.Suite.Package.identity(of: url)] = url
            }
            return locations
        }

        package var support: [Swift.String] {
            var products: [Swift.String] = []
            for call in Self.calls(in: Parser.parse(source: text)) where call.implicitFactory == "library" {
                guard let product = call.text("name"),
                    let targets = call.elements("targets"),
                    targets.contains(where: { Call.text($0)?.hasSuffix("Test Support") == true }),
                    !products.contains(product)
                else { continue }
                products.append(product)
            }
            return products
        }

        package var supporting: [(target: Swift.String, path: Git.Path)] {
            let calls = Self.calls(in: Parser.parse(source: text))
            let targets = calls.filter { $0.implicitFactory == "library" }.flatMap { call in
                call.elements("targets")?.compactMap(Call.text) ?? []
            }
            let declarations = Dictionary(
                calls.compactMap { call in
                    Self.isTarget(call) ? call.text("name").map { ($0, call) } : nil
                },
                uniquingKeysWith: { first, _ in first }
            )
            var seen: Swift.Set<Swift.String> = []
            return targets.filter { $0.hasSuffix("Test Support") && seen.insert($0).inserted }.compactMap { name in
                let path = declarations[name]?.text("path")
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
            let declared = calls.filter { $0.implicitFactory == "library" }
            for call in declared.filter({ !Self.isDynamic($0) }) + declared.filter(Self.isDynamic) {
                guard let product = call.text("name"),
                    let targets = call.elements("targets")
                else { continue }
                for element in targets {
                    guard let name = Call.text(element), !name.hasSuffix("Test Support"), named.insert(name).inserted,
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
            let call = Self.calls(in: tree).first { $0.implicitFactory == "testTarget" && $0.text("name") == name }
            guard let call, let path = Git.Path(rawValue: Self.trimmed(call.text("path") ?? "Tests/\(name)")) else { return nil }
            let stated = call.argument("swiftSettings").map { Syntax($0) }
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
                $0.implicitFactory == "library" && $0.text("name") == "\(product)" && Self.isDynamic($0)
            }
            let shared = Self.shared(in: tree)
            let variables = Self.variables(in: tree)
            return calls.filter(Self.isTarget).compactMap { call in
                guard let name = call.text("name"), !name.hasSuffix("Test Support"),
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
            calls: [Call]
        ) -> Fleet.Counted.Manifest.Library? {
            let declaration = calls.first { isTarget($0) && $0.text("name") == name }
            let path = declaration?.text("path")
            let stated = declaration?.argument("swiftSettings").map { Syntax($0) }
            let own = stated.map { Self.settings(in: $0) + Self.names(in: $0).flatMap { variables[$0] ?? [] } } ?? []
            var settings: [Swift.String] = []
            for setting in shared + own where !settings.contains(setting) { settings.append(setting) }
            guard let location = Git.Path(rawValue: trimmed(path ?? "Sources/\(name)")) else { return nil }
            let excluded = declaration?.elements("exclude")?.compactMap(Call.text) ?? []
            return .init(product: product, target: name, path: location, settings: settings, dynamic: dynamic, excluded: excluded.map(trimmed))
        }

        static func isTarget(_ call: Call) -> Swift.Bool {
            call.implicitFactory == "target" && !call.isDependency
        }

        static func isDynamic(_ library: Call) -> Swift.Bool {
            library.argument("type")?.trimmedDescription == ".dynamic"
        }

        package static func trimmed(_ text: Swift.String) -> Swift.String {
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
                guard let condition = Call(argument.expression), condition.implicitFactory == "when" else {
                    return argument.with(\.trailingComma, nil).trimmedDescription
                }
                let kept = condition.syntax.arguments.filter { $0.label?.text != "traits" }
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

        static func calls(in tree: SourceFileSyntax) -> [Call] {
            let calls = Calls(unset: .init(tree))
            calls.walk(tree)
            return calls.found
        }
    }

    private final class Settings: SyntaxVisitor {
        var found: [Swift.String] = []

        override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
            guard let name = Fleet.Counted.Manifest.Call(node).implicitFactory, Fleet.Counted.Manifest.kept.contains(name),
                node.arguments.allSatisfy({ Fleet.Counted.Manifest.isConstant($0.expression) }),
                !Fleet.Counted.Manifest.left.contains(node.arguments.first?.expression.trimmedDescription ?? "")
            else { return .visitChildren }
            let setting = Fleet.Counted.Manifest.untraited(node)
            if !found.contains(setting) { found.append(setting) }
            return .skipChildren
        }
    }

    private final class Calls: SyntaxVisitor {
        var found: [Fleet.Counted.Manifest.Call] = []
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
            found.append(.init(node))
            return .visitChildren
        }
    }
#endif
