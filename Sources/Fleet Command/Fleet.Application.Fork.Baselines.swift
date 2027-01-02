#if Command
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet

    extension Fleet.Application.Fork {
        @Memberwise
        package struct Baselines: Sendable, Command::Command.`Protocol` {
            package var placement: Swift.String = "work/placement.json"
            package var marks: Swift.String = "work/measured"
            package var repository: Swift.String = "\(Fleet.organization)/.github"
            package var ref: Swift.String = "main"
            package var workflow: Swift.String = "sweep-linux-release"
        }
    }

    extension Fleet.Application.Fork.Baselines {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "baselines",
                abstract: "Start a sweep for each fork whose stated baseline no sweep was started for.",
                discussion: """
                    --placement is rule.codes' placement.json. A fork of \(Fleet.forks) that is not archived and states the \
                    commit of its untouched original (baseline) is measured at that commit, unless its mark in --marks (a \
                    file named for the fork that holds a commit) holds it. The forks are started in runs of --workflow \
                    (without .yml) in --repository, several forks in a run, with the inputs only and at; a mark is \
                    written for each fork of a run that started. It starts through gh, with GH_TOKEN. The exit status is 0 \
                    when every run was started, 2 when one could not be, or the placement could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.placement, name: .long(.literal("placement")), placeholder: "file", help: .init(abstract: "rule.codes' placement.json (default: work/placement.json)."))
                Command::Command.Option(
                    \.marks,
                    name: .long(.literal("marks")),
                    placeholder: "directory",
                    help: .init(abstract: "The marks of the baselines started, one file each (default: work/measured).")
                )
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "The repository of the workflow (default: \(Fleet.organization)/.github).")
                )
                Command::Command.Option(\.ref, name: .long(.literal("ref")), placeholder: "branch", help: .init(abstract: "The branch the workflow runs on (default: main)."))
                Command::Command.Option(\.workflow, name: .long(.literal("workflow")), placeholder: "name", help: .init(abstract: "The sweep (default: sweep-linux-release)."))
            }
        }

        static func rows(_ placement: JSON) -> [Row] {
            (placement["placement"].array ?? []).compactMap { row in
                guard Swift.String(row["class"]) == "fork", row["archived"] != .bool(true) else { return nil }
                let repository = Swift.String(row["repository"])
                let prefix = "\(Fleet.forks)/"
                let baseline = Swift.String(row["baseline"])
                guard repository.hasPrefix(prefix), !baseline.isEmpty else { return nil }
                return Row(name: Swift.String(repository.dropFirst(prefix.count)), baseline: baseline)
            }
        }

        static func runs(_ rows: [Row], marked: (Swift.String) -> Swift.String?) -> [[Row]] {
            let owed = rows.filter { marked($0.name) != $0.baseline }
            var rest = owed[...]
            var runs: [[Row]] = []
            while !rest.isEmpty {
                runs.append(Swift.Array(rest.prefix(11)))
                rest = rest.dropFirst(11)
            }
            return runs
        }

        static func inputs(_ rows: [Row]) -> [Swift.String] {
            [
                "-f", "inputs[only]=\(rows.map(\.name).joined(separator: " "))",
                "-f", "inputs[at]=\(rows.map { "\($0.name)@\($0.baseline)" }.joined(separator: " "))",
            ]
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            var failed = false
            do throws(Fleet::Fleet.Error) {
                let rows = Self.rows(try Fleet.Application.Sweep.read(placement))
                let runs = Self.runs(rows) { name in
                    Fleet.CI.Command.text(atPath: "\(marks)/\(name)").map { Swift.String($0.filter { !$0.isWhitespace }) }
                }
                print("\(rows.count) forks state a baseline; \(runs.joined().count) are not yet measured there")
                try Fleet.Application.Compose.make(marks)
                for started in runs {
                    let answer = await Fleet.Application.Sweep.Claim.gh(
                        ["api", "-X", "POST", "repos/\(repository)/actions/workflows/\(workflow).yml/dispatches", "-f", "ref=\(ref)"]
                            + Self.inputs(started)
                    )
                    guard answer.code == 0 else {
                        Console.Output.error("rule codes fork baselines: \(workflow) could not be started\n")
                        failed = true
                        continue
                    }
                    for row in started { try Fleet.Application.Compose.write("\(row.baseline)\n", at: "\(marks)/\(row.name)") }
                    print("started \(workflow) for \(started.map(\.name).joined(separator: " "))")
                }
            } catch {
                Console.Output.error("rule codes fork baselines: \(error)\n")
                failed = true
            }
            if failed { Process.Exit.normal(2) }
        }
    }
#endif
