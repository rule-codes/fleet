#if Command
    internal import SwiftParser

    extension Manifest {
        public static func defaults(in text: Swift::String) -> Swift::Set<Swift::String>? {
            let visitor = ManifestDefaultTraitVisitor(tree: Parser.parse(source: text))
            guard visitor.defaults.count == 1, let only = visitor.defaults.first else { return nil }
            return only.traits
        }
    }
#endif
