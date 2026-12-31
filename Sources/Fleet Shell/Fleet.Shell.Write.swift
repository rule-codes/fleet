#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Command
    public import Fleet

    extension Fleet.Shell {
        public struct Write: Swift.Hashable {
            public let path: Fleet.Word
            public let manner: Manner
        }
    }

    extension Fleet.Shell.Write {
        init(_ stated: Git.Pathspec, manner: Manner, of shell: Fleet.Shell, in folder: File.Directory) {
            self.init(path: shell.absolute(.init(stated.rawValue), in: folder), manner: manner)
        }
    }

    extension Fleet.Shell.Write: Swift.Sendable {}
#endif
