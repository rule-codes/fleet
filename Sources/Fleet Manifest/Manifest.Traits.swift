#if Command
    internal import Product_Macro
    internal import SwiftParser
    internal import SwiftSyntax

    extension Manifest {
        @Memberwise
        public struct Traits: Sendable, Equatable {
            public var dependencies: [Dependency]
        }
    }

    extension Manifest.Traits {
        public func dependency(_ identity: Swift::String) -> Dependency? {
            dependencies.first { $0.identity == identity.lowercased() }
        }
    }

    extension Manifest.Traits {
        public func written(into source: Swift::String) -> (text: Swift::String, changes: [Change]) {
            let tree = Parser.parse(source: source)
            let visitor = Manifest.Traits.Visitor(tree: tree)
            var edits: [Swift::Int: (end: Swift::Int, text: Swift::String, change: Change)] = [:]
            for declaration in visitor.declarations {
                guard let dependency = dependency(declaration.identity) else { continue }
                let named = declaration.traits?.names ?? ["default"]
                let repaired = dependency.repaired(named)
                guard repaired != named else { continue }
                let removed = named.filter { !repaired.contains($0) }
                let added = repaired.filter { !named.contains($0) }
                let change = Change(identity: declaration.identity, added: added, removed: removed)
                if let traits = declaration.traits {
                    let kept = traits.elements.filter { !removed.contains($0.name) }.map(\.text)
                    let list = "[" + (kept + added.map { "\"\($0)\"" }).joined(separator: ", ") + "]"
                    edits[traits.start] = (traits.end, list, change)
                } else {
                    let list = "[" + repaired.map { "\"\($0)\"" }.joined(separator: ", ") + "]"
                    edits[declaration.end] = (declaration.end, ", traits: " + list, change)
                }
            }
            var bytes: [Swift::UInt8] = []
            var changes: [Change] = []
            var end = 0
            for (offset, byte) in source.utf8.enumerated() {
                if offset >= end, let edit = edits[offset] {
                    bytes += edit.text.utf8
                    changes.append(edit.change)
                    end = edit.end
                }
                if offset >= end { bytes.append(byte) }
            }
            return (Swift::String(decoding: bytes, as: Swift::UTF8.self), changes)
        }
    }

    extension Manifest.Traits: Swift.Hashable {}
#endif
