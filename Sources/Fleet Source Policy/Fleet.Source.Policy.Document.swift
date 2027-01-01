#if Command
    internal import Byte
    package import Git
    internal import NIST_FIPS_180
    import Fleet
    package import Lint_Check

    extension Fleet.Source.Policy {
        package struct Document: Equatable, Sendable {
            package let path: Git.Path
            package let contents: Swift.String
            package let digest: Lint_Place::Lint.Check.Profile.Digest
            package let schema: Swift.String

            package init(path: Git.Path, contents: Swift.String, schema: Swift.String) {
                self.path = path
                self.contents = contents
                self.schema = schema
                self.digest = .init(
                    NIST.FIPS.`180`.SHA256.digest(contents.utf8.map(Byte.init(_:))).hex
                )
            }
        }
    }
#endif
