#if Command
    package import Command
    package import Rule

    extension Rule.Application {
        package protocol Selection: Command::Command.`Protocol` where Failure == Rule::Rule.Error {
            typealias Body = @Sendable () async throws(Rule::Rule.Error) -> Void

            var step: any Command::Command.`Protocol` { get }

            var body: Body { get }

            init(step: some Command::Command.`Protocol`, body: @escaping Body)
        }
    }

    extension Rule.Application.Selection {
        package init<Step: Command::Command.`Protocol`>(_ step: Step) where Step.Failure == Rule::Rule.Error {
            self.init(step: step) { () async throws(Rule::Rule.Error) in
                var step = step
                try await step.run()
            }
        }

        package static func step<Step: Command::Command.`Protocol`>(_ step: Step) -> Command::Command.Subcommand.Case<Self, Step>
        where Step.Failure == Rule::Rule.Error {
            .init(Step.configuration.name, help: .init(abstract: Step.configuration.abstract), initial: { step }, map: { .init($0) })
        }

        package mutating func run() async throws(Rule::Rule.Error) {
            try await body()
        }
    }
#endif
