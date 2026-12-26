#if Command && !os(Windows)
    package import Rule
    import Rule_Shell

    extension Rule {
        package struct Guard {
            let shell: Rule.Shell

            package init(home: Swift.String) { self.shell = Rule.Shell(home: home, following: .stated) }
        }
    }
#endif
