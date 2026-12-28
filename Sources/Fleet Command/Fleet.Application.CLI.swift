#if Command
    package import Command
    package import Fleet

    extension Fleet.Application {
        package struct CLI: Fleet.Application.Selection {
            package let step: any Command::Command.`Protocol`
            package let body: Body

            package init(step: some Command::Command.`Protocol`, body: @escaping Body) {
                self.step = step
                self.body = body
            }
        }
    }

    extension Fleet.Application.CLI {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "codes",
                abstract: "Compose, lint and check the packages of rule.codes."
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Subcommand.Group {
                    Self.step(Fleet.Application.Lint())
                    Self.step(Fleet::Fleet.CI.Command())
                    Self.step(Fleet.Application.Shader())
                    Self.step(Fleet.Application.Compose())
                    Self.step(Fleet.Application.Workspace())
                    Self.step(Fleet.Application.Rename())
                    Self.step(Fleet.Application.Retire())
                    Self.step(Fleet.Application.Allocations())
                    Self.step(Fleet.Application.Coverage())
                    Self.step(Fleet.Application.Conformances())
                    Self.step(Fleet.Application.Laws())
                    Self.step(Fleet.Application.Benchmark())
                    Self.step(Fleet.Application.Standard())
                    Self.step(Fleet.Application.Unused())
                    Self.step(Fleet.Application.Waivers())
                    Self.step(Fleet.Application.Hops())
                    Self.step(Fleet.Application.Hidden())
                    Self.step(Fleet.Application.Secrets())
                    Self.step(Fleet.Application.Sweep(Fleet.Application.Sweep.Fetch()))
                    Self.step(Fleet.Application.Fork(Fleet.Application.Fork.Oracle()))
                    Self.step(Fleet.Application.Words())
                    Self.step(Fleet.Application.Readme())
                    Self.step(Fleet.Application.Tag())
                    Self.step(Fleet.Application.Release.check(.init()))
                    Self.step(Fleet.Application.Traits())
                    Self.step(Fleet.Application.Libraries())
                    Self.step(Fleet.Application.Context())
                    Self.step(Fleet.Application.Answers())
                    Self.step(Fleet.Application.Test())
                    Self.step(Fleet.Application.Errors())
                    Self.step(Fleet.Application.Break())
                    Self.step(Fleet.Application.Traps())
                }
            }
        }
    }
#endif
