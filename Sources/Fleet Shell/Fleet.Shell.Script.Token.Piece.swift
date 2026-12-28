#if Command && !os(Windows)
    import Fleet

    extension Fleet.Shell.Script.Token {
        enum Piece: Swift.Equatable {
            case stated(Swift.String)
            case code([Fleet.Shell.Script.Token])
        }
    }
#endif
