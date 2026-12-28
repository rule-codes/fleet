#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Command
    package import Rule

    extension Rule.Shell {
        package struct Write: Swift.Hashable {
            // swift-linter:disable:next raw concept
            // REASON: what a command writes to may be no valid path, and the guard still judges it by name
            package let path: Swift.String
            package let manner: Manner
        }
    }

    extension Rule.Shell.Write {
        init(_ stated: Git.Pathspec, below directories: [Swift.String], manner: Manner, of shell: Rule.Shell, in folder: File.Directory) {
            let word = directories.reversed().reduce(stated.rawValue) { word, directory in
                directory.isEmpty || Rule.Shell.isRooted(word) ? word : directory + "/" + word
            }
            self.init(path: shell.absolute(word, in: folder), manner: manner)
        }
    }
#endif
