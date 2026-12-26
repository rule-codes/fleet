#if Command
    internal import Rule

    extension Rule.Fork.Difference {
        package enum Fault: Swift.Sendable, Swift.Hashable {
            case kind(Swift.String)
            case platform(Swift.String)
        }
    }

    extension Rule.Fork.Difference.Fault {
        package var message: Swift.String {
            switch self {
            case .kind(let word):
                "`\(word)` is no kind of difference that this command knows; the kinds are "
                    + Rule.Fork.Difference.Kind.allCases.map { "`\($0.rawValue)`" }.joined(separator: ", ")

            case .platform(let word):
                "`\(word)` is no platform that this command knows; the platforms are "
                    + Rule.Fork.Difference.Platform.allCases.map { "`\($0.rawValue)`" }.joined(separator: ", ")
            }
        }
    }
#endif
