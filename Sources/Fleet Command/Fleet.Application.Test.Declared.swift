#if Command
    import Product_Macro
    import SwiftParser
    import SwiftSyntax
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Test {
        @Memberwise
        struct Declared: Equatable {
            let name: Swift.String
            let place: Fleet::Fleet.Limits.Place
        }
    }

    extension Fleet.Application.Test.Declared {
        static func all(in source: Swift.String, file: Swift.String) -> [Self] {
            let tree = Parser.parse(source: source)
            let reader = Reader(file: file, tree: tree)
            reader.walk(tree)
            return reader.found
        }
    }
#endif
