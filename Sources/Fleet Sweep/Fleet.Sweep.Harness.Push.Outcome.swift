#if Command
    package import Git
    internal import Fleet

    extension Fleet.Sweep.Harness.Push {
        package enum Outcome: Swift.Sendable, Swift.Equatable {
            case pushed(Git.Object.ID)
            case moved(Swift.String)
            case refused(Swift.String)
        }
    }

    extension Fleet.Sweep.Harness.Push.Outcome {
        package var commit: Git.Object.ID? {
            if case .pushed(let commit) = self { commit } else { nil }
        }

        package var reason: Swift.String {
            switch self {
            case .pushed: "pushed to main"
            case .moved(let reason), .refused(let reason): reason
            }
        }
    }
#endif
