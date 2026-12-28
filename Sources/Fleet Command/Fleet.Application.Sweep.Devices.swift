#if Command
    package import Command
    import Console
    import File_System
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        package struct Devices: Sendable, Command::Command.`Protocol` {
            package var repositories: Swift.String
            package var platforms: Swift.String
            package var output: Swift.String

            package init(repositories: Swift.String = "", platforms: Swift.String = "ios tvos watchos visionos", output: Swift.String = "") {
                self.repositories = repositories
                self.platforms = platforms
                self.output = output
            }
        }
    }

    extension Fleet.Application.Sweep.Devices {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "devices",
                abstract: "Check the input of a sweep of Apple's devices and write its platforms, joined by commas.",
                discussion: """
                    --repositories must name at least one repository; --platforms (separated by spaces) may name only \
                    ios, tvos, watchos and visionos, each once. It adds the line platforms=ios,... to --output (GitHub's \
                    step outputs), or prints it without --output. The exit status is 0 when the line is written, 1 when the \
                    input is refused, with the reason, and 2 when the line could not be written.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.repositories, name: .long(.literal("repositories")), placeholder: "name ...", help: .init(abstract: "The repositories to build, separated by spaces."))
                Command::Command.Option(\.platforms, name: .long(.literal("platforms")), placeholder: "platform ...", help: .init(abstract: "The platforms, separated by spaces."))
                Command::Command.Option(\.output, name: .long(.literal("output")), placeholder: "file", help: .init(abstract: "A file of step outputs to add platforms to."))
            }
        }

        package static func line(repositories: Swift.String, platforms: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            guard repositories.contains(where: { $0 != " " }) else { throw .configuration("name at least one repository") }
            let joined = platforms.split(separator: " ").joined(separator: ",")
            guard !Fleet::Fleet.Sweep.Device.named(joined).isEmpty else {
                throw .configuration("\(platforms) is not some of ios, tvos, watchos and visionos, each once")
            }
            return "platforms=\(joined)\n"
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let line: Swift.String
            do throws(Fleet::Fleet.Error) {
                line = try Self.line(repositories: repositories, platforms: platforms)
            } catch {
                Console.Output.error("::error::\(error)\n")
                Process.Exit.normal(1)
            }
            do throws(Fleet::Fleet.Error) {
                guard !output.isEmpty else {
                    print(line, terminator: "")
                    return
                }
                let path = try Fleet.Application.Compose.path(output)
                let earlier = File.System.Stat.exists(at: path) ? try Fleet::Fleet.Composition.text(at: path) : ""
                try Fleet.Application.Compose.write(earlier + line, at: output)
            } catch {
                Console.Output.error("rule codes sweep devices: \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }
#endif
