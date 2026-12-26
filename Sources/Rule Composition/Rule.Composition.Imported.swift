#if Command
    package import Rule
    internal import SwiftParser
    internal import SwiftSyntax

    extension Rule.Composition {
        package struct Imported: Swift.Sendable, Swift.Hashable {
            package let module: Swift.String
            package let reach: Reach
        }
    }

    extension Rule.Composition.Imported {
        package static func imports(in source: Swift.String, unmarked: Reach) -> [Self] {
            let visitor = Visitor(unmarked: unmarked)
            visitor.walk(Parser.parse(source: source))
            return visitor.imports
        }
    }
#endif
