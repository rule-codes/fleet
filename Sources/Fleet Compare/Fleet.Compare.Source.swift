#if Command
    package import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Compare {
        package struct Source: Sendable {
            package let declarations: [Declaration]

            package init(_ text: Swift.String) {
                let tree = Parser.parse(source: text)
                let visitor = Visitor(converter: SourceLocationConverter(fileName: "", tree: tree))
                visitor.walk(tree)
                self.declarations = visitor.found
            }
        }
    }
#endif
