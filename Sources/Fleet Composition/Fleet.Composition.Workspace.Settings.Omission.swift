#if Command
    internal import Git
    internal import Git_JSON
    internal import JSON
    internal import JSON_Macros
    internal import Fleet

    extension Fleet.Composition.Workspace.Settings {
        @Coded
        struct Omission: Swift.Sendable, Swift.Equatable {
            let path: Git::Git.Path
            let why: Swift.String
        }
    }
#endif
