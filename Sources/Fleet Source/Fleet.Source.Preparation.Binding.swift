#if Command
    package import JSON
    package import Fleet
    package import Lint_Check_Repair

    extension Fleet.Source.Preparation {
        package enum Binding: Sendable, Equatable {
            case package(Lint.Check.Subject.Binding)
        }
    }

    extension Fleet.Source.Preparation.Binding: JSON.Coded {
        package static var coder: Fleet.Source.Preparation.Binding.Coder { .init() }
    }
#endif
