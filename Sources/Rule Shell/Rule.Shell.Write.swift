#if Command && !os(Windows)
    import Git
    import Git_Command
    package import Rule

    extension Rule.Shell {
        package struct Write: Swift.Hashable {
            package let path: Swift.String
            package let manner: Manner
        }
    }

    extension Rule.Shell.Write {
        init(_ stated: Git.Pathspec, manner: Manner, of shell: Rule.Shell, in folder: Swift.String) {
            self.init(path: shell.absolute(stated.rawValue, in: folder), manner: manner)
        }
    }
#endif
