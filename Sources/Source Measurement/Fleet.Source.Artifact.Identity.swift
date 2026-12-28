#if Command
    internal import JSON_Macros
    internal import Product_Macro

    extension Fleet.Source.Artifact {
        @Coded
        @Memberwise
        package struct Identity: Hashable, Sendable {
            package let digest: Fleet::Fleet.Source.Artifact.Digest
            package let schema: Fleet::Fleet.Source.Artifact.Schema
        }
    }
#endif
