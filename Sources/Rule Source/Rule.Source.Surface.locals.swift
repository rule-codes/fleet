#if Command
    internal import Rule
    internal import SwiftSyntax

    extension Rule.Source.Surface {
        static func locals(in node: Syntax) -> [Declaration] {
            var found: [Declaration] = []
            for child in node.children(viewMode: .sourceAccurate) {
                if let function = child.as(FunctionDeclSyntax.self) { found += local(function) }
                found += locals(in: child)
            }
            return found
        }

        private static func local(_ function: FunctionDeclSyntax) -> [Declaration] {
            var types: [Swift.String] = []
            var holders: [Swift.String] = []
            for ancestor in sequence(first: Syntax(function), next: \.parent).dropFirst() {
                if let extended = ancestor.as(ExtensionDeclSyntax.self) {
                    types.append(Walker.normalized(extended.extendedType))
                } else if let decl = ancestor.as(DeclSyntax.self), decl.asProtocol((any DeclGroupSyntax).self) != nil {
                    types.append(Walker.name(of: decl))
                } else if let holder = holder(ancestor) {
                    holders.append(holder)
                }
            }
            guard !holders.isEmpty else { return [] }
            let type = types.reversed().joined(separator: ".")
            let path = holders.reversed().map { Walker.relative($0, to: type) }.joined(separator: "|")
            return Walker.shapes(of: DeclSyntax(function)).map { shape in
                .init(key: "\(type)|\(path)|local \(Walker.relative(shape.text, to: type))", parts: shape.parts, renames: [])
            }
        }

        private static func holder(_ node: Syntax) -> Swift.String? {
            if let binding = node.as(PatternBindingSyntax.self) {
                let type = binding.typeAnnotation.map { Walker.normalized($0.type) } ?? ""
                return "var \(Walker.normalized(binding.pattern)) \(type)"
            }
            if let accessor = node.as(AccessorDeclSyntax.self) { return accessor.accessorSpecifier.text }
            if node.is(DeinitializerDeclSyntax.self) { return "deinit" }
            guard let decl = node.as(DeclSyntax.self),
                decl.is(FunctionDeclSyntax.self) || decl.is(InitializerDeclSyntax.self) || decl.is(SubscriptDeclSyntax.self)
            else { return nil }
            return Walker.shapes(of: decl).first?.text
        }
    }
#endif
