#if Command
    package import JSON
    package import Fleet
    package import Source_Repair

    extension Fleet.Source.Preparation {
        package enum Binding: Sendable, Equatable {
            case package(Fleet::Fleet.Source.Subject.Binding)
        }
    }

    extension Fleet.Source.Preparation.Binding: JSON.Coded {
        package static var coder: Coder { Coder() }
    }
#endif
