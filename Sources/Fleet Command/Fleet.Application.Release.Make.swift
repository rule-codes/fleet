#if Command
    package import Command
    import File_System
    import Product_Macro
    package import Fleet

    extension Fleet.Application.Release {
        @Memberwise
        package struct Make: Sendable, Command::Command.`Protocol` {
            package var into: Swift.String = "release"
            package var remote: Swift.String = ""
        }
    }

    extension Fleet.Application.Release.Make {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "make",
                abstract: "Make the tags of a plan, lowest package first, in bare repositories on this machine.",
                discussion: """
                    The command reads <into>/plan.json, which rule codes release plan wrote. Before the first tag it copies the \
                    repositories of <remote> into <into>/before, tags the copies as the plan says, and builds a new project that \
                    takes every package of the plan by version from the lines of its README; when that fails, no tag is made. Then \
                    for each step, in order, \
                    pushes the release commit as the tag of its version to <remote>/\(Fleet.organization)/<name>. It reads the tag back \
                    and writes the step to <into>/made.json before it goes on, so a run that was stopped is continued by the \
                    same command: a step recorded, or whose tag is already there at the plan's commit, is not made again. A \
                    tag that is there at another commit stops the run, and so does the first push that is refused; no step \
                    after it is made. When the remote answers that a limit is reached, the command waits, twice as long each \
                    time, and tries that step again. --remote is a directory of bare repositories, as rule codes release copy \
                    makes them: every other address is refused, github.com with it, because the tags of \(Fleet.organization) are made only after its \
                    owner has confirmed the list and opened the rule that forbids them. The exit status is 0 when every tag \
                    is there, 2 when the run stopped.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "The directory of the plan and its checkouts (default: release)."))
                Command::Command.Option(
                    \.remote,
                    name: .long(.literal("remote")),
                    placeholder: "directory",
                    help: .init(abstract: "The directory that holds the bare repositories, as \(Fleet.organization)/<name>.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let command = self
            await Fleet.Application.Release.ended("make") { () async throws(Fleet::Fleet.Error) in
                let made = try await command.made()
                print("made \(made.new) tags, \(made.held) were there")
                return true
            }
        }

        func made(clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()) async throws(Fleet::Fleet.Error) -> (new: Swift.Int, held: Swift.Int) {
            let base = try await Self.local(remote)
            let root = try Fleet.Application.Tag.root(into)
            let steps = try Fleet.Application.Release.Step.steps(at: "\(root)/plan.json")
            guard !steps.isEmpty else { throw .configuration("\(root)/plan.json holds no step") }
            let record = "\(root)/made.json"
            var made: [Fleet.Application.Release.Step] =
                File.System.Stat.exists(at: try Fleet.Application.Compose.path(record)) ? try Fleet.Application.Release.Step.steps(at: record) : []
            guard made.allSatisfy(steps.contains) else { throw .configuration("\(record) is of another plan") }
            if made.isEmpty {
                var absent = false
                for step in steps {
                    let there = try await Self.tag(step.version, at: "\(base)/\(Fleet.organization)/\(step.name)")
                    if let there, there != step.release { throw Self.moved(step, to: there) }
                    absent = absent || there == nil
                }
                if absent { try await Self.proven(steps, in: root, beside: base) }
            }
            var new = 0
            for step in steps where !made.contains(step) {
                let address = "\(base)/\(Fleet.organization)/\(step.name)"
                switch try await Self.tag(step.version, at: address) {
                case step.release: break

                case nil:
                    try await Self.push(step, from: "\(root)/fleet/\(step.name)", to: address, clock: clock)
                    let there = try await Self.tag(step.version, at: address)
                    guard there == step.release else {
                        throw .repository("\(step.name) \(step.version) was pushed, and \(address) has \(there ?? "no such tag")")
                    }
                    new += 1

                case let other?:
                    throw Self.moved(step, to: other)
                }
                made.append(step)
                try Fleet.Application.Compose.write(Fleet.Application.Release.Step.text(made), at: record)
            }
            return (new, steps.count - new)
        }

        private static func moved(_ step: Fleet.Application.Release.Step, to other: Swift.String) -> Fleet::Fleet.Error {
            .repository("\(step.name) \(step.version) is there at \(other), and the plan has \(step.release): a version is never moved")
        }

        static func local(_ remote: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let refusal = Fleet::Fleet.Error.configuration(
                "--remote is a directory of bare repositories on this machine, not \"\(remote)\": the tags of \(Fleet.organization) are made only after its owner has opened the rule that forbids them"
            )
            guard remote.hasPrefix("/"), File(try Fleet.Application.Compose.path(remote)).stat.isDirectory else { throw refusal }
            guard try await Fleet.Application.Release.Derived.git(["ls-remote", "--get-url", remote]) == remote else { throw refusal }
            return remote
        }

        private static func tag(_ version: Swift.String, at address: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let listed = try await Fleet.Application.Release.Derived.git(["ls-remote", address, "refs/tags/\(version)"])
            return listed.split(separator: "\t").first.map(Swift.String.init)
        }

        private static func push(
            _ step: Fleet.Application.Release.Step,
            from checkout: Swift.String,
            to address: Swift.String,
            clock: some Swift.Clock<Swift.Duration>
        ) async throws(Fleet::Fleet.Error) {
            let program = ["git", "-C", checkout, "push", "--quiet", address, "\(step.release):refs/tags/\(step.version)"]
            var pushed = try await Fleet.Application.Sweep.Lint.run(program)
            for wait: Swift.UInt16 in [60, 120, 240, 480, 960, 1920] where pushed.code != 0 && isLimited(pushed.err) {
                print("\(step.name): the remote's limit is reached; trying again in \(wait) s")
                do { try await clock.sleep(for: .seconds(wait)) } catch { throw .process("the wait for \(step.name) was cancelled") }
                pushed = try await Fleet.Application.Sweep.Lint.run(program)
            }
            guard pushed.code == 0 else { throw .repository("\(step.name) \(step.version) was refused: \(pushed.err)") }
        }

        static func isLimited(_ error: Swift.String) -> Swift.Bool {
            let error = error.lowercased()
            return ["rate limit", "too many requests", "error: 429"].contains(where: error.contains)
        }
    }
#endif
