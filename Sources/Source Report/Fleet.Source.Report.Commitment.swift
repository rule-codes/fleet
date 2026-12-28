#if Command
    import Git
    internal import JSON_Macros

    extension Fleet.Source.Report {
        @Coded
        package struct Commitment: Equatable, Sendable {
            package let subjects: [Fleet::Fleet.Source.Subject]
            package let engines: [Engine]
            package let rules: [Check]
            package let requirements: [Requirement]
            package let predicates: [Predicate]
            package let predicateRequirements: [Predicate.Requirement]

            package init(
                subjects: [Fleet::Fleet.Source.Subject],
                engines: [Engine],
                rules: [Check],
                requirements: [Requirement],
                predicates: [Predicate],
                predicateRequirements: [Predicate.Requirement]
            ) {
                self.subjects = subjects.sorted { $0.identity < $1.identity }
                self.engines = engines.sorted { $0.id.token < $1.id.token }
                self.rules = rules.sorted {
                    ($0.id.engine.token, $0.id.token) < ($1.id.engine.token, $1.id.token)
                }
                self.requirements = requirements.sorted {
                    ($0.subject, $0.engine.token) < ($1.subject, $1.engine.token)
                }
                self.predicates = predicates.sorted {
                    ($0.id.engine.token, $0.id.token) < ($1.id.engine.token, $1.id.token)
                }
                self.predicateRequirements = predicateRequirements.sorted {
                    ($0.subject, $0.artifacts.map(\.description).joined(separator: "\u{0}"))
                        < ($1.subject, $1.artifacts.map(\.description).joined(separator: "\u{0}"))
                }
            }
        }
    }
#endif
