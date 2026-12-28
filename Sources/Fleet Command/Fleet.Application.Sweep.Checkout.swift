#if Command
    package import Command
    import Console
    import Process
    import Process_Current
    package import Fleet

    extension Fleet.Application.Sweep {
        package struct Checkout: Sendable, Command::Command.`Protocol` {
            package var directory: Swift.String
            package var branch: Swift.String

            package init(directory: Swift.String = "work/sweeps", branch: Swift.String = "sweeps") {
                self.directory = directory
                self.branch = branch
            }
        }
    }

    extension Fleet.Application.Sweep.Checkout {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "checkout",
                abstract: "Check out the branch that keeps the records into a worktree of the current checkout.",
                discussion: """
                    Run it in a checkout whose origin holds --branch. When origin has the branch, it is fetched and \
                    checked out at --directory as the local branch of that name, so `rule codes sweep keep` can commit \
                    on it. When origin does not have it, --directory gets a new branch of that name with no history. \
                    The exit status is 0 when --directory holds the branch, 1 when git could not make it.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.directory,
                    name: .long(.literal("directory")),
                    placeholder: "directory",
                    help: .init(abstract: "Where the branch is checked out (default: work/sweeps).")
                )
                Command::Command.Option(\.branch, name: .long(.literal("branch")), placeholder: "branch", help: .init(abstract: "The branch (default: sweeps)."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try await checkout()
            } catch {
                Console.Output.error("rule codes sweep checkout: \(error)\n")
                code = 1
            }
            Process.Exit.normal(code)
        }

        package func commands(remote: Swift.Bool) -> [[Swift.String]] {
            remote
                ? [
                    ["fetch", "-q", "origin", "\(branch):refs/remotes/origin/\(branch)"],
                    ["worktree", "add", "-q", "-B", branch, directory, "origin/\(branch)"],
                ]
                : [["worktree", "add", "-q", "--orphan", "-b", branch, directory]]
        }

        private func checkout() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let remote = try await Fleet.Application.Sweep.git(["ls-remote", "--exit-code", "origin", "refs/heads/\(branch)"]) == 0
            for command in commands(remote: remote) where try await Fleet.Application.Sweep.git(command) != 0 {
                print("::error::\(branch) could not be checked out at \(directory) (git \(command.joined(separator: " ")))")
                return 1
            }
            print(remote ? "\(branch) checked out at \(directory)" : "\(branch) is new at \(directory): origin does not have it")
            return 0
        }
    }
#endif
