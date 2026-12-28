#if Command
    package import Fleet

    extension Fleet.Source {
        package enum Bundle: Swift.String, CaseIterable, Sendable {
            case rule
            case product
        }
    }

    extension Fleet.Source.Bundle {
        package var token: Swift.String { rawValue }
    }
#endif
