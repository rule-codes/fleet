#if Command
    import Fleet
    package import Lint_Check

    extension Fleet.Source.Preparation {
        package struct Format: Sendable {
            package let executable: Swift.String
            package let tool: Lint.Check.Profile.Digest
            package let xcode: Swift.String?

            package init(
                executable: Swift.String,
                tool: Lint.Check.Profile.Digest,
                xcode: Swift.String? = nil
            ) {
                self.executable = executable
                self.tool = tool
                self.xcode = xcode
            }
        }
    }
#endif
