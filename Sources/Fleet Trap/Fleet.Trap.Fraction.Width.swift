#if Command
    internal import Fleet

    extension Fleet.Trap.Fraction {
        enum Width {
            case single
            case double
        }
    }

    extension Fleet.Trap.Fraction.Width {
        init?(_ type: Swift.String) {
            switch Fleet.Trap.Handed.unmarked(type) {
            case "Sd": self = .double
            case "Sf": self = .single
            default: return nil
            }
        }
    }
#endif
