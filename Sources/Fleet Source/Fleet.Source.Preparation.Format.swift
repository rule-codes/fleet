#if Command
    package import Fleet
    package import Source_Profile

    extension Fleet.Source.Preparation {
        package struct Format: Sendable {
            package let executable: Swift.String
            package let tool: Fleet::Fleet.Source.Profile.Digest
            package let xcode: Swift.String?

            package init(
                executable: Swift.String,
                tool: Fleet::Fleet.Source.Profile.Digest,
                xcode: Swift.String? = nil
            ) {
                self.executable = executable
                self.tool = tool
                self.xcode = xcode
            }
        }
    }
#endif
