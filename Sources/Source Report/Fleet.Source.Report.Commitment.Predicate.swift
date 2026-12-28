#if Command
    internal import JSON_Macros

    extension Fleet.Source.Report.Commitment {
        @Coded
        package struct Predicate: Equatable, Sendable {
            package let id: Fleet::Fleet.Source.Check.ID
            package let artifactKinds: [Fleet::Fleet.Source.Artifact.Kind]

            package init(
                id: Fleet::Fleet.Source.Check.ID,
                artifactKinds: [Fleet::Fleet.Source.Artifact.Kind]
            ) {
                self.id = id
                self.artifactKinds = artifactKinds.sorted()
            }
        }
    }
#endif
