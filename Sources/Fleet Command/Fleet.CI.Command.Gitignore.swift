#if Command
    package import Fleet
    import Fleet_CI_Canon

    extension Fleet.CI.Command {
        package enum Gitignore {
        }
    }

    extension Fleet.CI.Command.Gitignore {
        package static func parse(_ arguments: [String]) throws(Fleet.CI.Command.Gitignore.Error) -> Fleet.CI.Command.Gitignore.Action {
            guard let command = arguments.first else { throw .missingCommand }
            switch command {
            case "render-gitignore":
                let values = try values(arguments.dropFirst(), admitting: ["--canon", "--target"])
                guard let canon = values["--canon"] else {
                    throw .missingRequiredArgument("--canon")
                }
                return .render(canon: canon, target: values["--target"])

            default:
                throw .unknownCommand(command)
            }
        }

        package static func render(canon: String, target: String?) throws(Error) -> String {
            do throws(Fleet.CI.Canon.Gitignore.Render.Error) {
                return try Fleet.CI.Canon.Gitignore.Render(
                    canon: .init(canon)
                )(over: target.map(Fleet.CI.Canon.Gitignore.init))
            } catch {
                throw .invalidCanon(error.message)
            }
        }

        private static func values(
            _ arguments: ArraySlice<String>,
            admitting options: Set<String>
        ) throws(Error) -> [String: String] {
            var values: [String: String] = [:]
            var iterator = arguments.makeIterator()
            while let option = iterator.next() {
                guard options.contains(option) else { throw .unknownArgument(option) }
                guard let value = iterator.next(), !value.hasPrefix("--") else {
                    throw .missingValue(option)
                }
                guard values[option] == nil else { throw .duplicateArgument(option) }
                values[option] = value
            }
            return values
        }
    }
#endif
