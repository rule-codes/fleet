#if Command
    package import Command
    package import Rule

    extension Rule.Application {
        package struct CLI: Rule.Application.Selection {
            package let step: any Command::Command.`Protocol`
            package let body: Body

            package init(step: some Command::Command.`Protocol`, body: @escaping Body) {
                self.step = step
                self.body = body
            }
        }
    }

    extension Rule.Application.CLI {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "codes",
                abstract: "Compose, lint and check the packages of rule.codes."
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Subcommand.Group {
                    Self.step(Rule.Application.Lint())
                    Self.step(Rule::Rule.CI.Command())
                    Self.step(Rule.Application.Shader())
                    Self.step(Rule.Application.Compose())
                    Self.step(Rule.Application.Workspace())
                    Self.step(Rule.Application.Rename())
                    Self.step(Rule.Application.Retire())
                    Self.step(Rule.Application.Allocations())
                    Self.step(Rule.Application.Coverage())
                    Self.step(Rule.Application.Conformances())
                    Self.step(Rule.Application.Laws())
                    Self.step(Rule.Application.Benchmark())
                    Self.step(Rule.Application.Standard())
                    Self.step(Rule.Application.Unused())
                    Self.step(Rule.Application.Waivers())
                    Self.step(Rule.Application.Hops())
                    Self.step(Rule.Application.Hidden())
                    Self.step(Rule.Application.Secrets())
                    Self.step(Rule.Application.Sweep(Rule.Application.Sweep.Fetch()))
                    Self.step(Rule.Application.Fork(Rule.Application.Fork.Oracle()))
                    Self.step(Rule.Application.Words())
                    Self.step(Rule.Application.Readme())
                    Self.step(Rule.Application.Tag())
                    Self.step(Rule.Application.Release.check(.init()))
                    Self.step(Rule.Application.Traits())
                    Self.step(Rule.Application.Libraries())
                    Self.step(Rule.Application.Context())
                    Self.step(Rule.Application.Answers())
                    Self.step(Rule.Application.Test())
                    Self.step(Rule.Application.Errors())
                    Self.step(Rule.Application.Break())
                    Self.step(Rule.Application.Traps())
                }
            }
        }
    }
#endif
