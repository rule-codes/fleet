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
        init(_ stated: Git.Pathspec, below directories: [Swift.String], manner: Manner, of shell: Fleet.Shell, in folder: File.Directory) {
            let word = directories.reversed().reduce(stated.rawValue) { word, directory in
                directory.isEmpty || Fleet.Shell.isRooted(word) ? word : directory + "/" + word
            }
            self.init(path: shell.absolute(word, in: folder), manner: manner)
        }
    }

    extension Fleet.Shell.Write: Swift.Sendable {}
#endif
