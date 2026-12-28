#if Command
    package import Git
    internal import Git_JSON
    internal import JSON_Macros

    extension Fleet.Source.Report.Commitment.Predicate {
        @Coded
        package struct Requirement: Equatable, Sendable {
            package let subject: Swift.String
            package let artifacts: [Git.Path]
            package let predicates: [Fleet::Fleet.Source.Check.ID]

            package init(
                subject: Swift.String,
                artifacts: [Git.Path],
                predicates: [Fleet::Fleet.Source.Check.ID]
            ) {
                self.subject = subject
                self.artifacts = artifacts.sorted()
                self.predicates = predicates.sorted {
                    ($0.engine.token, $0.token) < ($1.engine.token, $1.token)
                }
            }
        }
    }
#endif
