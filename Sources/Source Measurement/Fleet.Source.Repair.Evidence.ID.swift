#if Command
    import Product_Macro

    extension Fleet.Source.Repair.Evidence {
        @Memberwise
        package struct ID: Hashable, Sendable {
            package let file: Swift.String
            package let rule: Fleet::Fleet.Source.Check.ID
        }
    }

    extension Fleet.Source.Repair.Evidence {
        package var id: ID { .init(file: file, rule: rule) }
    }
#endif
