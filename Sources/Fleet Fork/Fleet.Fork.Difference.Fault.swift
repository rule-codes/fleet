#if Command
    internal import Fleet

    extension Fleet.Fork.Difference {
        package enum Fault: Swift.Sendable, Swift.Hashable {
            case kind(Swift.String)
            case platform(Swift.String)
            case counts
        }
    }

    extension Fleet.Fork.Difference.Fault {
        package var message: Swift.String {
            switch self {
            case .kind(let word):
                "`\(word)` is no kind of difference that this command knows; the kinds are `"
                    + Fleet.Fork.Difference.Kind.allCases.map(\.rawValue).joined(separator: "`, `") + "`"

            case .counts:
                "an allocates item is written ``- allocates `Module.name`: <held> against <original>: <cause>``"

            case .platform(let word):
                "`\(word)` is no platform that this command knows; the platforms are `"
                    + Fleet.Fork.Difference.Platform.allCases.map(\.rawValue).joined(separator: "`, `") + "`"
            }
        }
    }
#endif
