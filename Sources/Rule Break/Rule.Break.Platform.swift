#if Command
    internal import Rule
    internal import SwiftOperators
    internal import SwiftParser
    internal import SwiftSyntax

    extension Rule.Break {
        package struct Platform: Sendable, Hashable {
            let system: Swift.String
            let architecture: Swift.String
            let flags: [Swift.String: Swift.Bool]

            package init(system: Swift.String, architecture: Swift.String, flags: [Swift.String: Swift.Bool] = [:]) {
                self.system = system
                self.architecture = architecture
                self.flags = flags
            }
        }
    }

    extension Rule.Break.Platform {
        #if arch(arm64)
            private static let machine = "arm64"
        #else
            private static let machine = "x86_64"
        #endif

        package init() { self.init(system: "Linux") }

        package init(system: Swift.String, flags: [Swift.String: Swift.Bool] = [:]) { self.init(system: system, architecture: Self.machine, flags: flags) }

        private static let libraries = [
            "Darwin": "macOS", "Glibc": "Linux", "Musl": "Linux", "Android": "Android", "Bionic": "Android", "WinSDK": "Windows", "ucrt": "Windows",
            "CRT": "Windows", "WASILibc": "WASI", "AppKit": "macOS", "AVFoundation": "macOS", "Cocoa": "macOS", "Combine": "macOS", "CoreData": "macOS",
            "CoreGraphics": "macOS", "CoreImage": "macOS", "CoreLocation": "macOS", "CoreText": "macOS", "CryptoKit": "macOS", "Metal": "macOS", "ObjectiveC": "macOS", "OSLog": "macOS",
            "Network": "macOS", "QuartzCore": "macOS", "Security": "macOS", "SwiftData": "macOS", "SwiftUI": "macOS", "UIKit": "macOS", "WatchKit": "macOS",
            "WebKit": "macOS", "os": "macOS",
        ]

        private static let wide: Swift.Set<Swift.String> = ["arm64", "x86_64"]

        private static let apple: Swift.Set<Swift.String> = ["macOS", "iOS", "tvOS", "watchOS", "visionOS"]

        private static let machines: Swift.Set<Swift.String> = ["simulator", "macCatalyst"]

        func compiled(_ node: IfConfigDeclSyntax) -> [IfConfigClauseSyntax] {
            var compiled: [IfConfigClauseSyntax] = []
            for clause in node.clauses {
                let known = clause.condition.map(holds) ?? true
                if known != false { compiled.append(clause) }
                if known == true { break }
            }
            return compiled
        }

        package func compiles(_ text: Swift.String) -> Swift.Bool {
            let tree = OperatorTable.standardOperators.foldAll(Parser.parse(source: text)) { _ in }
            guard let file = tree.as(SourceFileSyntax.self) else { return true }
            return holds(file.statements)
        }

        package func tests(in text: Swift.String) -> (declared: Swift.Int, compiled: Swift.Int) {
            let tree = OperatorTable.standardOperators.foldAll(Parser.parse(source: text)) { _ in }
            let every = Tests { Swift.Array($0.clauses) }
            every.walk(tree)
            let some = Tests(compiled)
            some.walk(tree)
            return (every.count, some.count)
        }

        private final class Tests: SyntaxVisitor {
            var count = 0
            let clauses: (IfConfigDeclSyntax) -> [IfConfigClauseSyntax]

            init(_ clauses: @escaping (IfConfigDeclSyntax) -> [IfConfigClauseSyntax]) {
                self.clauses = clauses
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
                for clause in clauses(node) { walk(clause) }
                return .skipChildren
            }

            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                let attributed = node.attributes.contains { element in
                    guard let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription else { return false }
                    return name == "Test" || name.hasSuffix(".Test") || name.hasSuffix("::Test")
                }
                if attributed { count += 1 }
                return .visitChildren
            }

            override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
                if node.inheritanceClause?.inheritedTypes.contains(where: { $0.type.trimmedDescription.hasSuffix("XCTestCase") }) == true { count += 1 }
                return .visitChildren
            }
        }

        private func holds(_ items: CodeBlockItemListSyntax) -> Swift.Bool {
            items.contains { item in
                guard let conditional = item.item.as(IfConfigDeclSyntax.self) else { return true }
                return compiled(conditional).contains { clause in
                    guard let elements = clause.elements else { return false }
                    return elements.as(CodeBlockItemListSyntax.self).map(holds) ?? true
                }
            }
        }

        private func holds(_ condition: ExprSyntax) -> Swift.Bool? {
            if let literal = condition.as(BooleanLiteralExprSyntax.self) { return literal.literal.tokenKind == .keyword(.true) }
            if let tuple = condition.as(TupleExprSyntax.self), let only = tuple.elements.first, tuple.elements.count == 1 { return holds(only.expression) }
            if let prefix = condition.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "!" { return holds(prefix.expression).map { !$0 } }
            if let infix = condition.as(InfixOperatorExprSyntax.self), let sign = infix.operator.as(BinaryOperatorExprSyntax.self)?.operator.text {
                guard sign == "&&" || sign == "||" else { return nil }
                let sides = [holds(infix.leftOperand), holds(infix.rightOperand)]
                let deciding = sign == "||"
                if sides.contains(deciding) { return deciding }
                return sides.contains(nil) ? nil : !deciding
            }
            if let flag = condition.as(DeclReferenceExprSyntax.self) { return flags[flag.baseName.text] }
            guard let call = condition.as(FunctionCallExprSyntax.self), let given = call.arguments.first?.expression.trimmedDescription else { return nil }
            switch call.calledExpression.trimmedDescription {
            case "os": return given == system
            case "arch": return given == architecture
            case "targetEnvironment": return Self.machines.contains(given) ? false : nil
            case "_runtime": return (given == "_ObjC") == Self.apple.contains(system)
            case "_endian": return Self.wide.contains(architecture) ? given == "little" : nil
            case "_pointerBitWidth": return Self.wide.contains(architecture) ? given == "_64" : nil
            case "canImport": return Self.libraries[given].flatMap { $0 == system ? nil : false }
            default: return nil
            }
        }
    }
#endif
