#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Source.Surface {
        struct Parameters {
            private(set) var keys: Swift.Set<Swift.String> = []
        }
    }

    extension Fleet.Source.Surface.Parameters {
        init(of tree: Syntax) {
            read(tree)
        }

        private mutating func read(_ node: Syntax) {
            if let parameter = node.as(FunctionParameterSyntax.self), let key = Self.key(of: parameter) { keys.insert(key) }
            for child in node.children(viewMode: .sourceAccurate) { read(child) }
        }

        static func key(of parameter: FunctionParameterSyntax) -> Swift.String? {
            guard let list = parameter.parent?.as(FunctionParameterListSyntax.self),
                let place = list.firstIndex(of: parameter),
                let head = Fleet.Source.Surface.Ancestors(following: list.parent).first(Self.head)
            else { return nil }
            let owner = Fleet.Source.Surface.Conformances.owner(of: Syntax(parameter)) ?? ""
            let labels = list.map { "\($0.firstName.text):" }.joined()
            let type = Fleet.Source.Surface.Walker.relative(Fleet.Source.Surface.Walker.normalized(parameter.type), to: owner)
            return "\(owner)|\(head)(\(labels))|\(list.distance(from: list.startIndex, to: place)) \(type)"
        }

        private static func head(of node: Syntax) -> Swift.String? {
            if let function = node.as(FunctionDeclSyntax.self) { return "func \(function.name.text)" }
            if let initializer = node.as(InitializerDeclSyntax.self) { return "init\(initializer.optionalMark?.text ?? "")" }
            return node.is(SubscriptDeclSyntax.self) ? "subscript" : nil
        }
    }
#endif
