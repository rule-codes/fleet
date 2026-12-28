#if Command
    import Product_Macro

    extension Fleet.Source.Repair.Transaction {
        @Memberwise
        package struct Member: Sendable {
            package let plan: Fleet::Fleet.Source.Repair.Plan
            package let subject: Fleet::Fleet.Source.Subject.Binding
            package let profile: Fleet::Fleet.Source.Profile.Digest
            package let sources: Fleet::Fleet.Source.Files.Digest
            package let files: Fleet::Fleet.Source.Repair.Disk
        }
    }
#endif
