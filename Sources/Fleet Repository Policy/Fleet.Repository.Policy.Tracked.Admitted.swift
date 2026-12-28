#if Command
    public import Git
    public import Fleet

    extension Fleet.Repository.Policy.Tracked {
        public enum Admitted {}
    }

    extension Fleet.Repository.Policy.Tracked.Admitted {
        public static let names: Swift.Set<Swift.String> = ["README.md", "LICENSE.md", "LICENSE-COMMERCIAL.md", "NOTICE.md", ".gitignore"]

        public static let root: Swift.Set<Git.Path> = [".spi.yml"]

        public static let fixtures: Swift.Set<Git.Path> = ["Tests/Fixtures/Reasons.json", "Tests/Fixtures/Standard.json"]

        public static let yaml: Swift.Set<Swift.String> = ["yml", "yaml"]

        public static let c: Swift.Set<Swift.String> = ["c", "h", "modulemap"]

        public static let lock: Swift.String = "Migrations.lock"
    }
#endif
