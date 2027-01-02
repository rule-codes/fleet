#if Command
    import Fleet
    import SwiftSyntax

    extension Reader {
        static func holding(_ node: StructDeclSyntax, at line: Swift.Int) -> Fleet.Required.Holding? {
            let keeping: Swift.Set<Swift.String> = ["frozen", "usableFromInline", "safe", "available", "dynamicMemberLookup"]
            guard isWritten(node.attributes, among: keeping) else { return nil }
            var found: [Fleet.Required.Holding] = []
            for member in node.memberBlock.members {
                if member.decl.is(IfConfigDeclSyntax.self) || member.decl.is(MacroExpansionDeclSyntax.self) { return nil }
                guard let variable = member.decl.as(VariableDeclSyntax.self),
                    !variable.modifiers.contains(where: { $0.name.text == "static" })
                else { continue }
                let isKept = isWritten(variable.attributes, among: keeping) && !variable.modifiers.contains { $0.name.text == "lazy" }
                for binding in variable.bindings {
                    if let block = binding.accessorBlock, !isObserving(block) { continue }
                    guard isKept, let name = binding.pattern.as(IdentifierPatternSyntax.self).map({ plain($0.identifier) }),
                        let type = binding.typeAnnotation?.type
                    else { return nil }
                    found.append(.init(line: line, name: name, type: type.trimmed))
                }
            }
            return found.count == 1 ? found.first : nil
        }

        static func isWritten(_ attributes: AttributeListSyntax, among known: Swift.Set<Swift.String>) -> Swift.Bool {
            attributes.allSatisfy { known.contains($0.as(AttributeSyntax.self)?.attributeName.trimmedDescription ?? "") }
        }

        static func isObserving(_ block: AccessorBlockSyntax) -> Swift.Bool {
            guard case .accessors(let accessors) = block.accessors else { return false }
            return accessors.allSatisfy { ["willSet", "didSet"].contains($0.accessorSpecifier.text) }
        }
    }
#endif
