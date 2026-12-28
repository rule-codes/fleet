#if Command
    import Product_Macro

    extension Fleet.Source.Repair {
        @Memberwise
        package struct Plan: Sendable {
            package let subject: Fleet::Fleet.Source.Subject.Binding
            package let profile: Fleet::Fleet.Source.Profile.Digest
            package let sources: Fleet::Fleet.Source.Files.Digest
            package let operations: [Fleet::Fleet.Source.Repair.Operation]
            package let refusals: [Fleet::Fleet.Source.Repair.Refusal]
            package let postconditions: [Fleet::Fleet.Source.Repair.Postcondition]
        }
    }
#endif
