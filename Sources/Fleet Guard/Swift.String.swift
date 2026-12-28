#if Command && !os(Windows)
    import Git
    import Git_Command

    extension Swift.String {
        init(_ revision: Git.Revision) {
            self = revision.rawValue
        }
    }
#endif
