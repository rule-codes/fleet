#if Command
    import File_System
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Sweep {
        static func owed(_ file: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            let path = try Fleet.Application.Compose.path(file)
            guard File.System.Stat.exists(at: path) else { return [] }
            return Swift.Set(try Fleet::Fleet.Composition.text(at: path).split(whereSeparator: \.isWhitespace).map(Swift.String.init))
        }
    }
#endif
