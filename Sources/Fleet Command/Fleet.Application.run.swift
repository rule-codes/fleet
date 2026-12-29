#if Command
    import Command
    public import Fleet
    public import Fleet_Policy

    extension Fleet::Fleet.Application {
        public static func run(under policy: Fleet::Fleet.Policy, arguments: [Swift.String] = Swift.CommandLine.arguments) async {
            await Fleet::Fleet.Policy.$current.withValue(policy) {
                guard !Runner.isInvoked(as: arguments) else {
                    Runner.main(arguments)
                    return
                }
                Fleet.Application.Version.follow(arguments: arguments)
                await Command::Command.main(Program.self, initial: .codes(.init(Lint())), arguments: [Swift.String](arguments.dropFirst()))
            }
        }
    }
#endif
