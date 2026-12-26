#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script.Token {
        enum Piece: Swift.Equatable {
            case stated(Swift.String)
            case code([Rule.Shell.Script.Token])
        }
    }
#endif
