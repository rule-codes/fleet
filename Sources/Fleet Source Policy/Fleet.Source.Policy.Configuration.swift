#if Command
    import Product_Macro
    import Fleet
    package import Lint_Check

    extension Fleet.Source.Policy {
        @Memberwise
        package struct Configuration: Sendable {
            package let engine: Lint_Place::Lint.Check.Engine.ID
            package let predicate: Lint_Place::Lint.Check.Rule.ID
        }
    }
#endif
