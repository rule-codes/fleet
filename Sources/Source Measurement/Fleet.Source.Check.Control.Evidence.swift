#if Command
    internal import JSON_Macros
    internal import Product_Macro

    extension Fleet.Source.Check.Control {
        @Coded
        @Memberwise
        package struct Evidence: Sendable {
            package let identity: Swift.String
            package let rule: Fleet::Fleet.Source.Check.ID
            package let expectation: Fleet::Fleet.Source.Artifact.Purpose.Control.Expectation
            package let actualFindings: Swift.Int
            package let verdict: Fleet::Fleet.Source.Artifact.Verdict
        }
    }
#endif
