#if Command
    package import Git
    internal import Git_JSON
    internal import JSON_Macros

    extension Fleet.Source.Report.Commitment {
        @Coded
        package struct Requirement: Equatable, Sendable {
            package let subject: Swift.String
            package let engine: Fleet::Fleet.Source.Engine.ID
            package let artifacts: [Git.Path]
            package let rules: [Fleet::Fleet.Source.Check.ID]

            package init(
                subject: Swift.String,
                engine: Fleet::Fleet.Source.Engine.ID,
                artifacts: [Git.Path],
                rules: [Fleet::Fleet.Source.Check.ID]
            ) {
                self.subject = subject
                self.engine = engine
                self.artifacts = artifacts.sorted()
                self.rules = rules.sorted { ($0.engine.token, $0.token) < ($1.engine.token, $1.token) }
            }
        }
    }
#endif
