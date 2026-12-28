#if Command
    package import Command
    package import Fleet

    extension Fleet.Application {
        package protocol Selection: Command::Command.`Protocol` where Failure == Fleet::Fleet.Error {
            typealias Body = @Sendable () async throws(Fleet::Fleet.Error) -> Void

            var step: any Command::Command.`Protocol` { get }

            var body: Body { get }

            init(step: some Command::Command.`Protocol`, body: @escaping Body)
        }
    }

    extension Fleet.Application.Selection {
        package init<Step: Command::Command.`Protocol`>(_ step: Step) where Step.Failure == Fleet::Fleet.Error {
            self.init(step: step) { () async throws(Fleet::Fleet.Error) in
                var step = step
                try await step.run()
            }
        }

        package static func step<Step: Command::Command.`Protocol`>(_ step: Step) -> Command::Command.Subcommand.Case<Self, Step>
        where Step.Failure == Fleet::Fleet.Error {
            .init(Step.configuration.name, help: .init(abstract: Step.configuration.abstract), initial: { step }, map: { .init($0) })
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            try await body()
        }
    }
#endif
