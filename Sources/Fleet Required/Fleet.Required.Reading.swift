#if Command
    package import Fleet

    extension Fleet.Required {
        package enum Reading: Hashable, Sendable {
            case test
            case value(of: Swift.String?, branches: [Branch])
        }
    }
#endif
