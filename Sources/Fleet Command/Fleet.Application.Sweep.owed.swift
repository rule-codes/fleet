#if Command
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        static func owed(_ file: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            let path = try Fleet.Application.Compose.path(file)
            guard File.System.Stat.exists(at: path) else { return [] }
            return Swift.Set(try Fleet::Fleet.Composition.text(at: path).split(whereSeparator: \.isWhitespace).map(Swift.String.init))
        }

        static func times(_ file: Swift.String) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.Times {
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(file)) else { return .init(seconds: [:]) }
            return .init(json: try Fleet.Application.Sweep.read(file))
        }
    }
#endif
