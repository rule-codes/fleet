#if Command
    import Fleet

    extension Fleet.Application.Context {
        package enum Part: Sendable, Equatable {
            case texts
            case rules
            case one(Swift.String)
        }
    }

    extension Fleet.Application.Context.Part {
        static func stated(_ name: Swift.String) -> Self? {
            switch name {
            case "": nil
            case "texts": .texts
            case "rules": .rules
            default: .one(name)
            }
        }
    }
#endif
