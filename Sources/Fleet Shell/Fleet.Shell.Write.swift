#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Command
    public import Fleet

    extension Fleet.Shell {
        public struct Write: Swift.Hashable {
            // swift-linter:disable:next raw concept
            // REASON: what a command writes to may be no valid path, and the guard still judges it by name
            public let path: Swift.String
            public let manner: Manner
        }
    }

    extension Fleet.Shell.Write {
        init(_ stated: Git.Pathspec, manner: Manner, of shell: Fleet.Shell, in folder: File.Directory) {
            self.init(path: shell.absolute(stated.rawValue, in: folder), manner: manner)
        }
    }

    extension Fleet.Shell.Write: Swift.Sendable {}
#endif
