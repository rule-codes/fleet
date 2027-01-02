#if Command
    package import Command
    import Console
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Git

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Keep: Sendable, Command::Command.`Protocol` {
            package var directory: Swift.String = "work/sweeps"
            package var branch: Swift.String = "sweeps"
            package var message: Swift.String = ""
            package var body: Swift.String = ""
            package var name: Swift.String = Fleet.Instance.current.author.name
            package var email: Swift.String = Fleet.Instance.current.author.address
        }
    }

    extension Fleet.Application.Sweep.Keep {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "keep",
                abstract: "Commit every change in a checkout of the branch that keeps the records, and push it.",
                discussion: """
                    It adds every change in --directory, commits it as --name and --email with --message and --body, and \
                    pushes it to --branch of origin. A push that another push beat rebases on the branch and tries again, \
                    up to 5 times. The exit status is 0 when the commit is pushed or there is nothing to commit, and 1 \
                    when it could not be committed or pushed.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.directory,
                    name: .long(.literal("directory")),
                    placeholder: "directory",
                    help: .init(abstract: "The checkout of the branch (default: work/sweeps).")
                )
                Command::Command.Option(\.branch, name: .long(.literal("branch")), placeholder: "branch", help: .init(abstract: "The branch to push to (default: sweeps)."))
                Command::Command.Option(\.message, name: .long(.literal("message")), placeholder: "text", help: .init(abstract: "The commit's subject."))
                Command::Command.Option(\.body, name: .long(.literal("body")), placeholder: "text", help: .init(abstract: "The commit's body (default: none)."))
                Command::Command.Option(\.name, name: .long(.literal("name")), placeholder: "name", help: .init(abstract: "The commit's author (default: the instance's)."))
                Command::Command.Option(\.email, name: .long(.literal("email")), placeholder: "address", help: .init(abstract: "The commit author's email address (default: the instance's)."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            guard !message.isEmpty else {
                Console.Output.error("rule codes sweep keep: --message is needed\n")
                Process.Exit.normal(2)
            }
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await keep()
            } catch {
                Console.Output.error("rule codes sweep keep: \(error)\n")
                code = 1
            }
            Process.Exit.normal(code)
        }

        package func commit() -> [Swift.String] {
            var arguments = ["-c", "user.name=\(name)", "-c", "user.email=\(email)", "commit", "-q", "-m", message]
            if !body.isEmpty { arguments += ["-m", body] }
            return arguments
        }

        func keep(clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()) async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            guard try await git(["add", "-A"]) == 0 else {
                print("The changes in \(directory) could not be added.")
                return 1
            }
            if try await git(["diff", "--cached", "--quiet"]) == 0 {
                print("Nothing to keep in \(directory).")
                return 0
            }
            guard try await git(commit()) == 0 else {
                print("The changes in \(directory) could not be committed.")
                return 1
            }
            for pause: Swift.UInt8 in [3, 6, 9, 12, 15] {
                if try await git(["push", "-q", "origin", "HEAD:\(branch)"]) == 0 {
                    print("Kept on \(branch): \(message)")
                    return 0
                }
                _ = try await git(["-c", "user.name=\(name)", "-c", "user.email=\(email)", "pull", "-q", "--rebase", "origin", branch])
                do { try await clock.sleep(for: .seconds(pause)) } catch {}
            }
            print("The commit could not be pushed to \(branch) after 5 tries.")
            return 1
        }

        private func git(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.Int {
            try await Fleet.Application.Sweep.git(["-C", directory] + arguments)
        }
    }
#endif
