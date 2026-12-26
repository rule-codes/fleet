#if Command && !os(Windows)
    package import Rule

    extension Rule.Shell {
        package struct Write: Swift.Hashable {
            package let path: Swift.String
            package let manner: Manner
        }
    }
#endif
