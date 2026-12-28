#if Command
    package import Git
    internal import Fleet
    package import Version

    extension Fleet.Source.Policy.Engine {
        package enum Pin: Sendable, Equatable {
            case release(Version.Semantic)
            case branch(Git.Branch)
        }
    }

    extension Fleet.Source.Policy.Engine.Pin: CustomStringConvertible {
        package var description: Swift.String {
            switch self {
            case .release(let version): version.description
            case .branch(let branch): branch.description
            }
        }
    }
#endif
