#if Command
    package import Fleet

    extension Fleet.Counted {
        package enum Original: Hashable {
            case counted(Swift.Int)
            case lacks
            case lacksOverload(Swift.String)
            case uncounted(Swift.String)
        }
    }

    extension Fleet.Counted.Original {
        package static func holds(count: Swift.Int, expected: Swift.Int, original: Fleet.Counted.Original?, stated: Swift.Int? = nil) -> Swift.Bool {
            if let stated { return count <= stated }
            if case .counted(let before) = original { return count <= before }
            return expected == 0 ? count == 0 : count <= expected
        }

        package var text: Swift.String {
            switch self {
            case .counted(let count): "original \(count)"
            case .lacks: "the original has no such call"
            case .lacksOverload(let call): "the original has no such overload: \(call)"
            case .uncounted(let reason): "not counted in the original: \(reason)"
            }
        }
    }
#endif
