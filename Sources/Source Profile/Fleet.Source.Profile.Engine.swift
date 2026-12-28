#if Command
    package import JSON

    extension Fleet.Source.Profile {
        package struct Engine: Equatable, Sendable {
            package let id: Fleet::Fleet.Source.Engine.ID
            package let executable: Swift.String
            package let tool: Digest
            package let configuration: Configuration
            package let environment: [Swift.String: Swift.String]
            package let artifactKinds: [Fleet::Fleet.Source.Artifact.Kind]
            package let rules: [Fleet::Fleet.Source.Check.ID]

            package init(
                id: Fleet::Fleet.Source.Engine.ID,
                executable: Swift.String,
                tool: Digest,
                environment: [Swift.String: Swift.String] = [:],
                artifactKinds: [Fleet::Fleet.Source.Artifact.Kind],
                rules: [Fleet::Fleet.Source.Check.ID],
                configuration: Configuration
            ) {
                self.id = id
                self.executable = executable
                self.tool = tool
                self.configuration = configuration
                self.environment = environment
                self.artifactKinds = artifactKinds.sorted()
                self.rules = rules.sorted {
                    ($0.engine.token, $0.token) < ($1.engine.token, $1.token)
                }
            }
        }
    }

    extension Fleet.Source.Profile.Engine: JSON.Coded {
        package static var coder: Coder { Coder() }
    }
#endif
