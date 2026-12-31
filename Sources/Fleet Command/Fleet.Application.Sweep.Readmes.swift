#if Command
    package import Command
    import Console
    import File_System
    import Git
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Readmes: Sendable, Command::Command.`Protocol` {
            package var work: Swift.String = "work"
            package var site: Swift.String = "https://github.com"
            package var run: Swift.String = ""
        }
    }

    extension Fleet.Application.Sweep.Readmes {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "readmes",
                abstract: "Commit each README a sweep generated anew to its repository's main, and say so in the sweep's lines.",
                discussion: """
                    The work directory holds the lines readme-<shard>.jsonl and the generated files readmes/<name>.md that \
                    `rule codes sweep reports` wrote, each made of the interface read at the line's commit. Where main \
                    stands at that commit, README.md becomes the generated file in one commit that names itself generated \
                    and changes no other file; GitHub starts no CI run for it. Where main moved, the next sweep makes the README of the new \
                    head. In both cases the line becomes notrun: a README is judged only after the generator had its turn, \
                    so a change of the generator makes no repository red. A README that could not be pushed stays red, with \
                    the reason, and so does one that holds a person's text the generator does not write; of that one only the lines the generator owns \
                    are renewed, from readmes/licence/<name>.md, in the README.md that main holds now, in a commit that says so. PUSH_TOKEN_<ORGANIZATION> \
                    is the token that pushes to an organization, as for `rule codes sweep push`; where it is not set, the lines of that \
                    organization become notrun, since no repository is at fault. The exit status is 0 when the \
                    lines are written, 2 when the work directory could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(
                    \.site,
                    name: .long(.literal("site")),
                    placeholder: "address",
                    help: .init(abstract: "Where the repositories are, as <site>/<owner>/<name> (default: https://github.com).")
                )
                Command::Command.Option(\.run, name: .long(.literal("run")), placeholder: "address", help: .init(abstract: "The address of the workflow run, for the commits."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                try await commit()
            } catch {
                Console.Output.error("rule codes sweep readmes: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        static func renewal(run: Swift.String) -> Swift.String {
            let made = "Written by `rule codes readme` of rule \(Fleet.Application.Version.built.prefix(9)), from the published offer."
            return "Renew the generator's lines of README.md (generated)\n\n\(made)\n" + (run.isEmpty ? "" : "\(run)\n") + "[skip ci]"
        }

        static func message(run: Swift.String) -> Swift.String {
            let made = "Written by `rule codes readme` of rule \(Fleet.Application.Version.built.prefix(9)), from the interface the sweep read."
            return "Write README.md again (generated)\n\n\(made)\n" + (run.isEmpty ? "" : "\(run)\n") + "[skip ci]"
        }

        private func commit() async throws(Fleet::Fleet.Error) {
            let work = try Fleet.Application.Conformances.absolute(self.work)
            let push = Fleet.Application.Sweep.Push(work: work, site: site)
            await push.authorize()
            let checkouts = "\(work)/readmecheckouts"
            Fleet.Application.Sweep.remove(checkouts)
            defer { Fleet.Application.Sweep.remove(checkouts) }
            let message = Self.message(run: run)
            for entry in try Fleet.Application.Sweep.Graph.entries(of: work).sorted() where entry.hasPrefix("readme-") && entry.hasSuffix(".jsonl") {
                var lines = ""
                for json in try Fleet.Application.Sweep.lines("\(work)/\(entry)") {
                    var line: Sweep::Sweep.Readme
                    do throws(JSON.Error) {
                        line = try .init(json: json)
                    } catch {
                        throw .configuration("a line of \(entry) is no README's: \(error)")
                    }
                    let file = "\(work)/readmes/\(line.check.name).md"
                    let licence = "\(work)/readmes/licence/\(line.check.name).md"
                    if line.check.state == .red, File(try Fleet.Application.Compose.path(file)).stat.isFile {
                        if push.isAuthorized(for: line.check.owner) {
                            let outcome = await push.push(
                                line.check.name,
                                owner: line.check.owner,
                                proven: line.check.sha.description,
                                change: .readme(file),
                                message: message,
                                into: checkouts
                            )
                            line = Fleet::Fleet.Sweep.Reports.readme(line, after: outcome)
                        } else {
                            line = Fleet::Fleet.Sweep.Reports.readme(line, without: Fleet.Application.Sweep.Push.variable(line.check.owner))
                        }
                        print("\(line.check.owner)/\(line.check.name)\t\(line.check.state)\t\(line.check.detail)")
                    } else if line.check.state == .red, File(try Fleet.Application.Compose.path(licence)).stat.isFile, push.isAuthorized(for: line.check.owner) {
                        let outcome = await push.push(
                            line.check.name,
                            owner: line.check.owner,
                            proven: line.check.sha.description,
                            change: .licence(licence),
                            message: Self.renewal(run: run),
                            into: checkouts
                        )
                        line = Fleet::Fleet.Sweep.Reports.readme(line, renewed: outcome)
                        print("\(line.check.owner)/\(line.check.name)\t\(line.check.state)\t\(line.check.detail)")
                    }
                    lines += try line.written().serialize() + "\n"
                }
                try Fleet.Application.Compose.write(lines, at: "\(work)/\(entry)")
            }
        }
    }
#endif
