#if Command
    import Product_Macro

    extension Rule.Source.Repair {
        @Memberwise
        package struct Plan: Sendable {
            package let subject: Rule::Rule.Source.Subject.Binding
            package let profile: Rule::Rule.Source.Profile.Digest
            package let sources: Rule::Rule.Source.Files.Digest
            package let operations: [Rule::Rule.Source.Repair.Operation]
            package let refusals: [Rule::Rule.Source.Repair.Refusal]
            package let postconditions: [Rule::Rule.Source.Repair.Postcondition]
        }
    }
#endif
