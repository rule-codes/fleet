#if Command
    public import Git
    public import Fleet

    extension Fleet.Repository.Policy.Prose {
        public enum Admitted {}
    }

    extension Fleet.Repository.Policy.Prose.Admitted {
        public static let root: Swift.Set<Git.Path> = ["README.md", "LICENSE.md", "LICENSE-COMMERCIAL.md", "NOTICE.md"]

        public static let package: Swift.Set<Swift.String> = ["README.md", "LICENSE.md", "LICENSE-COMMERCIAL.md", "NOTICE.md"]

        package static var repositories: Swift.Set<Fleet.Repository.Slug> { Fleet.Instance.current.prose }

        public static let organization: Swift.Set<Swift.String> = [
            "SECURITY.md", "CONTRIBUTING.md", "CODE_OF_CONDUCT.md", "SUPPORT.md", "GOVERNANCE.md",
            "profile/README.md",
        ]
    }
#endif
