#if Command
    internal import Fleet
    package import SwiftSyntax

    extension Fleet.Required {
        package struct Holding: Hashable, Sendable {
            package let line: Swift.Int
            package let name: Swift.String
            package let type: TypeSyntax

            package init(line: Swift.Int, name: Swift.String, type: TypeSyntax) {
                self.line = line
                self.name = name
                self.type = type
            }
        }
    }
#endif
