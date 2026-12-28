#if Command
    import Product_Macro

    extension Fleet.Source {
        @Memberwise
        package struct Finding: Hashable, Sendable {
            package let rule: Fleet.Source.Check.ID
            package let diagnostic: Diagnostic.Record
            package let repair: Repair.Capability
        }
    }

    extension Fleet.Source.Finding {
        package var demoted: Self {
            .init(
                rule: rule,
                diagnostic: .init(
                    location: diagnostic.location,
                    severity: .warning,
                    identifier: diagnostic.identifier,
                    message: diagnostic.message
                ),
                repair: repair
            )
        }
    }
#endif
