#if Command
    internal import JSON_Macros
    internal import Product_Macro

    extension Fleet.Source.Artifact {
        @Coded
        @Memberwise
        package struct Evidence: Sendable {
            package let subject: Swift.String
            package let artifact: Fleet::Fleet.Source.Artifact
            package let predicate: Fleet::Fleet.Source.Check.ID
            package let actual: Fleet::Fleet.Source.Artifact.Identity
            package let expected: Fleet::Fleet.Source.Artifact.Identity
            package let verdict: Fleet::Fleet.Source.Artifact.Verdict
        }
    }
#endif
