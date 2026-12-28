#if Command
    internal import JSON_Macros

    extension Fleet.Source.Report.Commitment {
        @Coded
        package struct Engine: Equatable, Sendable {
            package let id: Fleet::Fleet.Source.Engine.ID
            package let artifactKinds: [Fleet::Fleet.Source.Artifact.Kind]
            package let controlPolicy: Controls

            package init(
                id: Fleet::Fleet.Source.Engine.ID,
                artifactKinds: [Fleet::Fleet.Source.Artifact.Kind],
                controlPolicy: Controls = .required
            ) {
                self.id = id
                self.artifactKinds = artifactKinds.sorted()
                self.controlPolicy = controlPolicy
            }
        }
    }
#endif
