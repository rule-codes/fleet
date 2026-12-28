#if Command
    internal import Fleet
    import Fleet_CI_Canon

    extension Fleet.CI.Command.Gitignore {
        package enum Action: Sendable, Equatable {
            case render(canon: String, target: String?)
        }
    }
#endif
