#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script {
        enum Token: Swift.Equatable {
            case name(Swift.String)
            case number(Swift.Int)
            case text([Piece])
            case symbol(Swift.Unicode.Scalar)
            case line
        }
    }

    extension Rule.Shell.Script.Token {
        static func character(_ scalar: Swift.Unicode.Scalar) -> Self { .symbol(scalar) }
    }
#endif
