#if Command
    import Product_Macro
    package import Fleet
    package import Lint_Check

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Lint: Sendable {
            package let document: Document
            package let rules: [Lint_Place::Lint.Check.Rule.ID]
            package let correctable: [Lint_Place::Lint.Check.Rule.ID]
        }
    }
#endif
