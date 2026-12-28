#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Break {
        struct Errors: Sendable, Hashable {
            private var types: Swift.Set<Swift.String> = []
            private var streamed: Swift.Set<Swift.String> = []
        }
    }

    extension Fleet.Break.Errors {
        init(in trees: [Syntax]) {
            self.init()
            for tree in trees { gather(tree) }
        }

        private mutating func gather(_ node: Syntax) {
            if let inherited = node.asProtocol((any DeclGroupSyntax).self)?.inheritanceClause?.inheritedTypes {
                let type = Fleet.Break.Declaration.types(around: node).joined(separator: ".")
                let names = inherited.map(\.type.trimmedDescription)
                if names.contains(where: ["Error", "Swift.Error", "Swift::Error"].contains) { types.insert(type) }
                if names.contains(where: ["TextOutputStreamable", "Swift.TextOutputStreamable", "Swift::TextOutputStreamable"].contains) { streamed.insert(type) }
            }
            if node.is(CodeBlockSyntax.self) || node.is(AccessorBlockSyntax.self) { return }
            for child in node.children(viewMode: .sourceAccurate) { gather(child) }
        }

        func isText(_ node: Syntax) -> Swift.Bool {
            if types.isEmpty { return false }
            if let variable = node.as(VariableDeclSyntax.self) {
                guard let name = Fleet.Break.Declaration.name(of: variable), Fleet.Break.Visitor.texts.contains(name) else { return false }
                return types.contains(Fleet.Break.Declaration.types(around: node).joined(separator: "."))
            }
            guard let function = node.as(FunctionDeclSyntax.self), function.name.text == "write" else { return false }
            let parameters = function.signature.parameterClause.parameters
            guard parameters.count == 1, parameters.first?.firstName.text == "to", parameters.first?.type.trimmedDescription.hasPrefix("inout ") == true else { return false }
            let type = Fleet.Break.Declaration.types(around: node).joined(separator: ".")
            return types.contains(type) && streamed.contains(type)
        }
    }
#endif
