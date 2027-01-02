#if Command
    package import Command
    import Console
    import Environment
    import File_System
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Time

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Alarm: Sendable, Command::Command.`Protocol` {
            package var check: Swift.String = ""
            package var run: Swift.String = ""
            package var reason: Swift.String = ""
            package var repository: Swift.String = ""
            package var summary: Swift.String = ""
            package var measured: Swift.Bool = false
            package var machine: Swift.Bool = false
            package var red: Swift.Bool = false
        }
    }

    extension Fleet.Application.Sweep.Alarm {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "alarm",
                abstract: "Open, update or close the issue that says a check of the sweep does not measure, or a build is red.",
                discussion: """
                    One open issue per check, titled "The <check> check of the sweep does not measure", in \
                    --repository (default: \(Fleet.organization)/.github). Without --measured it opens the issue, or updates the \
                    open one and keeps the time since when the check has not measured. With --measured it closes the \
                    open one, and does nothing when none is open. With --machine it is another issue of the same \
                    check, "The machine or the network fails the <check> check of the sweep", for a package whose \
                    attempts failed so three times in a row; with --measured that did not happen. With --red it is the issue "The <check> build is \
                    red" of a build that measured and failed, with --reason as its findings; with --red --measured the build \
                    was green. The issue carries no label: it asks nothing of the \
                    owner. It reads and writes through gh with GH_TOKEN. Without GH_TOKEN, or when gh fails, the \
                    alarm is written to --summary with a warning. The exit status is 0 when the issue says what the \
                    run found, 1 when it could only be written to the summary, 2 when the check or the run is not \
                    named.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.check, name: .long(.literal("check")), placeholder: "check", help: .init(abstract: "A platform of the sweep, or a check."))
                Command::Command.Option(\.run, name: .long(.literal("run")), placeholder: "address", help: .init(abstract: "The address of the workflow run."))
                Command::Command.Option(\.reason, name: .long(.literal("reason")), placeholder: "text", help: .init(abstract: "Why the run did not measure."))
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "The repository of the issue (default: \(Fleet.organization)/.github).")
                )
                Command::Command.Option(\.summary, name: .long(.literal("summary")), placeholder: "file", help: .init(abstract: "Where the alarm goes when no issue can be written."))
                Command::Command.Flag(\.measured, name: .long(.literal("measured")), help: .init(abstract: "The run measured: close the check's open issue."))
                Command::Command.Flag(\.machine, name: .long(.literal("machine")), help: .init(abstract: "The issue about the machine or the network, not about the check."))
                Command::Command.Flag(\.red, name: .long(.literal("red")), help: .init(abstract: "The issue of a build that is red, not of a check that does not measure."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            guard !check.isEmpty, !run.isEmpty else {
                Console.Output.error("rule codes sweep alarm: --check and --run are needed\n")
                Process.Exit.normal(2)
            }
            let repository = self.repository.isEmpty ? "\(Fleet.organization)/.github" : self.repository
            let now = Self.time(at: Swift.Int(Time.Instant.realtime().seconds))
            let alarm = Fleet::Fleet.Sweep.Alarm(check: check, run: run, now: now, machine: machine, red: red)
            do throws(Fleet::Fleet.Error) {
                guard !(Environment.read("GH_TOKEN") ?? "").isEmpty else { throw .process("GH_TOKEN is not set") }
                try await write(alarm, in: repository)
            } catch {
                print("::warning::no issue in \(repository) for the \(check) check: \(error)")
                if measured { return }
                do throws(Fleet::Fleet.Error) {
                    try append("### \(alarm.title)\n\n\(alarm.body(reason: reason, earlier: nil))")
                } catch {
                    Console.Output.error("rule codes sweep alarm: \(error)\n")
                }
                Process.Exit.normal(1)
            }
        }

        static func time(at seconds: Swift.Int) -> Swift.String { Fleet.Application.Sweep.Claim.text(seconds) ?? "an unknown time" }

        func write(_ alarm: Fleet::Fleet.Sweep.Alarm, in repository: Swift.String) async throws(Fleet::Fleet.Error) {
            var open: (number: Swift.Int, body: Swift.String)?
            for page in 1...20 {
                let listed = await Fleet.Application.Sweep.Claim.gh(["api", "repos/\(repository)/issues?state=open&per_page=100&page=\(page)"])
                guard listed.code == 0, let issues = Fleet.Application.Sweep.Start.parsed(listed.out), let held = issues.array else {
                    throw .process("the issues of \(repository) cannot be read")
                }
                open = alarm.open(issues: issues)
                if open != nil || held.count < 100 { break }
            }
            if measured {
                guard let open else { return }
                let issue = "repos/\(repository)/issues/\(open.number)"
                try await gh(["api", "\(issue)/comments", "-f", "body=\(alarm.measured)"])
                try await gh(["api", "-X", "PATCH", issue, "-f", "state=closed", "-f", "state_reason=completed"])
                print("closed \(repository)#\(open.number)")
                return
            }
            let body = alarm.body(reason: reason, earlier: open?.body)
            if let open {
                try await gh(["api", "-X", "PATCH", "repos/\(repository)/issues/\(open.number)", "-f", "body=\(body)"])
                print("updated \(repository)#\(open.number)")
            } else {
                try await gh(["api", "repos/\(repository)/issues", "-f", "title=\(alarm.title)", "-f", "body=\(body)"])
                print("opened an issue in \(repository): \(alarm.title)")
            }
        }

        private func gh(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) {
            guard await Fleet.Application.Sweep.Claim.gh(arguments).code == 0 else {
                throw .process("gh \(arguments.prefix(3).joined(separator: " ")) failed")
            }
        }

        private func append(_ text: Swift.String) throws(Fleet::Fleet.Error) {
            guard !summary.isEmpty else { return print(text) }
            let path = try Fleet.Application.Compose.path(summary)
            let earlier = File.System.Stat.exists(at: path) ? try Fleet::Fleet.Composition.text(at: path) : ""
            try Fleet.Application.Compose.write(earlier + text, at: summary)
        }
    }
#endif
