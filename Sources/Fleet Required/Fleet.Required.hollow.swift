#if Command
    internal import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Required {
        package static func hollow(in texts: some Swift.Sequence<Swift.String>) -> Swift.Set<Swift.String> {
            let hollows = Hollows(viewMode: .sourceAccurate)
            for text in texts { hollows.walk(Parser.parse(source: text)) }
            return hollows.found.subtracting(hollows.filled)
        }
    }

    final class Hollows: SyntaxVisitor {
        var found: Swift.Set<Swift.String> = []
        var filled: Swift.Set<Swift.String> = []

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = (Reader.enclosing(Syntax(node)) + [Reader.plain(node.name)]).joined(separator: ".")
            if Self.isHollow(node) { found.insert(name) } else { filled.insert(name) }
            return .visitChildren
        }

        static func isHollow(_ node: StructDeclSyntax) -> Swift.Bool {
            let isPlain = node.attributes.allSatisfy { element in
                guard let attribute = element.as(AttributeSyntax.self) else { return false }
                return Admissions.harmless.contains(attribute.attributeName.trimmedDescription)
            }
            return isPlain
                && node.memberBlock.members.allSatisfy { member in
                    if member.decl.is(IfConfigDeclSyntax.self) || member.decl.is(MacroExpansionDeclSyntax.self) { return false }
                    guard let variable = member.decl.as(VariableDeclSyntax.self), !variable.modifiers.contains(where: { $0.name.text == "static" })
                    else { return true }
                    return variable.bindings.allSatisfy { !isStored($0) }
                }
        }

        static func isStored(_ binding: PatternBindingSyntax) -> Swift.Bool {
            guard let block = binding.accessorBlock else { return true }
            guard case .accessors(let accessors) = block.accessors else { return false }
            return accessors.contains { ["willSet", "didSet"].contains($0.accessorSpecifier.text) }
        }
    }
#endif
