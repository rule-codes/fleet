#if Command
    package import Fleet

    extension Fleet.CI.Command {
        package enum Error: Swift.Error {
            case command(Fleet.CI.Command.Gitignore.Error)
            case unreadable(String)
        }
    }

    extension Fleet.CI.Command.Error {
        package var message: String {
            switch self {
            case .command(let error): error.message

            case .unreadable(let path): "could not read `\(path)`"
            }
        }
    }
#endif
