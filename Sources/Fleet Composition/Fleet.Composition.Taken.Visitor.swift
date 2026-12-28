#if Command
    internal import Git
    internal import Package_Manager_Model
    internal import Fleet
    internal import SwiftParser
    internal import SwiftSyntax
    internal import Version

    extension Fleet.Composition.Taken {
        final class Visitor: SyntaxVisitor {
            var taken: [Fleet.Composition.Taken] = []

            init() {
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                if node.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "package" {
                    taken.append(Self.taken(node))
                }
                return .visitChildren
            }
        }
    }

    extension Fleet.Composition.Taken.Visitor {
        static func taken(_ call: FunctionCallExprSyntax) -> Fleet.Composition.Taken {
            func argument(_ label: Swift.String) -> ExprSyntax? { call.arguments.first { $0.label?.text == label }?.expression }
            if let path = argument("path") {
                return .init(address: literal(path) ?? path.trimmedDescription, says: "path: \(path.trimmedDescription)")
            }
            guard let place = argument("url") ?? argument("id") else { return .init(address: call.trimmedDescription, says: "no url, id or path") }
            let address = literal(place) ?? place.trimmedDescription
            for argument in call.arguments {
                switch argument.label?.text {
                case "url", "id", "name", "traits": continue
                case let label: return requirement(label, argument.expression, of: address)
                }
            }
            return .init(address: address, says: "no version")
        }

        private static func requirement(_ label: Swift.String?, _ value: ExprSyntax, of address: Swift.String) -> Fleet.Composition.Taken {
            let says = label.map { "\($0): \(value.trimmedDescription)" } ?? value.trimmedDescription
            let kind: Swift.String
            let text: Swift.String?
            if let label {
                (kind, text) = (label, literal(value))
            } else if let call = value.as(FunctionCallExprSyntax.self), let member = call.calledExpression.as(MemberAccessExprSyntax.self) {
                (kind, text) = (member.declName.baseName.text, call.arguments.first.flatMap { literal($0.expression) })
            } else {
                return .init(address: address, says: says, requirement: range(value))
            }
            guard let text else { return .init(address: address, says: says) }
            let version = Version.Semantic(parsing: text)
            let read: Package.Requirement? =
                switch kind {
                case "from", "upToNextMajor": version.map { .from($0) }
                case "upToNextMinor": version.map { .upToNextMinor(from: $0) }
                case "exact": version.map { .exact($0) }
                case "branch": Git.Branch(rawValue: text).map { .branch($0) }
                case "revision": Git.Object.ID(rawValue: text).map { .revision($0) }
                default: nil
                }
            return .init(address: address, says: read.map(Fleet.Composition.Taken.says) ?? says, requirement: read)
        }

        private static func range(_ value: ExprSyntax) -> Package.Requirement? {
            guard let elements = value.as(SequenceExprSyntax.self)?.elements.map({ $0 }), elements.count == 3,
                let mark = elements[1].as(BinaryOperatorExprSyntax.self)?.operator.text,
                let lower = literal(elements[0]).flatMap({ Version.Semantic(parsing: $0) }),
                let upper = literal(elements[2]).flatMap({ Version.Semantic(parsing: $0) })
            else { return nil }
            return switch mark {
            case "..<": .range(.init(lower: .inclusive(lower), upper: .exclusive(upper)))
            case "...": .range(.init(lower: .inclusive(lower), upper: .inclusive(upper)))
            default: nil
            }
        }

        private static func literal(_ expression: ExprSyntax) -> Swift.String? {
            expression.as(StringLiteralExprSyntax.self)?.representedLiteralValue
        }
    }
#endif
