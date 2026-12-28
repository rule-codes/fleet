#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Coverage {
        @Memberwise
        package struct Position: Sendable, Hashable, Comparable {
            package let line: Swift.Int
            package let column: Swift.Int
        }
    }

    extension Fleet.Coverage.Position {
        package static func < (lhs: Fleet.Coverage.Position, rhs: Fleet.Coverage.Position) -> Swift.Bool {
            (lhs.line, lhs.column) < (rhs.line, rhs.column)
        }
    }
#endif
