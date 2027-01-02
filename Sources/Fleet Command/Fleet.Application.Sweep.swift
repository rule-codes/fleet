#if Command
    import Async
    import Async_Fanout
    package import Command
    import File_System
    import Git
    import Git_Client
    import JSON
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application {
        package struct Sweep: Fleet.Application.Selection {
            package let step: any Command::Command.`Protocol`
            package let body: Body

            package init(step: some Command::Command.`Protocol`, body: @escaping Body) {
                self.step = step
                self.body = body
            }
        }
    }

    extension Fleet.Application.Sweep {
        static func read(_ file: Swift.String) throws(Fleet::Fleet.Error) -> JSON {
            let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file))
            do throws(JSON.Error) {
                return try JSON.parse(text)
            } catch {
                throw .configuration("\(file) is not JSON: \(error)")
            }
        }

        static func lines(_ file: Swift.String) throws(Fleet::Fleet.Error) -> [JSON] {
            let path = try Fleet.Application.Compose.path(file)
            guard File.System.Stat.exists(at: path) else { return [] }
            var lines: [JSON] = []
            for line in try Fleet::Fleet.Composition.text(at: path).split(separator: "\n") where !line.isEmpty {
                do throws(JSON.Error) {
                    lines.append(try JSON.parse(Swift.String(line)))
                } catch {
                    throw .configuration("a line of \(file) is not JSON: \(error)")
                }
            }
            return lines
        }

        static func heads(_ file: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: Head] {
            var heads: [Swift.String: Head] = [:]
            for head in try read(file).array ?? [] {
                let owner = Swift.String(head["owner"])
                heads[Swift.String(head["name"])] = Head(
                    sha: Swift.String(head["sha"]),
                    owner: owner.isEmpty ? Fleet.organization : owner,
                    former: (head["former"].array ?? []).map { Swift.String($0) },
                    isUnreadable: Swift.Bool(head["unreadable"]) == true,
                    main: Swift.String(head["main"] as JSON?)
                )
            }
            return heads
        }

        static func renames(in heads: [Swift.String: Head]) -> Fleet::Fleet.Sweep.Renames {
            var present: [Swift.String: Fleet::Fleet.Repository.Slug] = [:]
            for (name, head) in heads {
                for former in head.former { present[former] = .init(owner: head.owner, name: name) }
            }
            return .init(present)
        }

        static func graph(_ file: Swift.String) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Plan.Node] {
            (try read(file).array ?? []).map(Fleet::Fleet.Composition.Plan.Node.init(json:))
        }

        static let pauses: [Swift.Int?] = [5, 10, 15, nil]

        static func unfetched(_ error: Swift.String) -> [Sweep::Sweep.Attempt] {
            guard !Fleet::Fleet.Sweep.Outage.refused(in: error) else {
                return [.init(kind: .failed, detail: "its checkout is \(Fleet::Fleet.Sweep.Outage.unreadable)")]
            }
            return pauses.map { _ in .init(kind: .network, detail: "its checkout could not be fetched") }
        }

        static func text(_ error: Git.Client.Error) -> Swift.String {
            guard case .command(let arguments, _, _, let stderr) = error else { return "\(error)" }
            return "git \(arguments.joined(separator: " ")): \(Swift.String(decoding: stderr, as: Swift.UTF8.self))"
        }

        static func fetch(
            _ name: Swift.String,
            at head: Head,
            into directory: Swift.String,
            site: Swift.String = "https://github.com",
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()
        ) async throws(Fleet::Fleet.Error) {
            let sha = head.sha
            let address = "\(site)/\(head.owner)/\(name)"
            guard let origin = Git.Remote.Location(rawValue: address) else { throw .repository("\(address) is no remote of \(name)") }
            let root = "\(directory)/\(name)"
            guard !File(try Fleet.Application.Compose.path("\(root)/.git")).stat.isDirectory else { return }
            guard let object = Git.Object.ID(rawValue: sha) else { throw .repository("\(sha) is not the commit of \(name)") }
            let path = try Fleet.Application.Compose.path(root)
            var last = ""
            for pause in pauses {
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                        remove(root)
                        do throws(Git.Client.Error) {
                            let client = Git.Client()
                            try client.initialize(at: path, worktree: .created)
                            try client.fetch(
                                address,
                                object: object,
                                into: try Self.reference("refs/remotes/origin/main"),
                                depth: .one,
                                at: path
                            )
                            try client.checkout(detached: object, at: path)
                            try client.branch("main", at: object, in: path)
                            try client.remote("origin", url: origin, at: path)
                        } catch {
                            throw .repository(Self.text(error))
                        }
                    }
                    return
                } catch {
                    last = "\(error)"
                }
                if let pause { await Async.Bell().wait(.seconds(pause), least: .zero, clock: clock) }
            }
            remove(root)
            throw .repository("cannot fetch \(head.owner)/\(name) at \(sha): \(last)")
        }

        static func reference(_ name: Swift.String) throws(Git.Client.Error) -> Git.Ref.Name {
            do throws(Git.Ref.Name.Error) {
                return try Git.Ref.Name(name)
            } catch {
                throw .object(name)
            }
        }

        package static func remove(_ text: Swift.String) {
            let path: File.Path
            do { path = try Fleet.Application.Compose.path(text) } catch { return }
            guard File.System.Stat.exists(at: path) else { return }
            do { try File.System.Delete.delete(at: path, contents: .deleted) } catch {}
        }
    }

    extension Fleet.Application.Sweep {
        static func fetch(
            _ names: [Swift.String],
            heads: [Swift.String: Head],
            into directory: Swift.String,
            site: Swift.String = "https://github.com"
        ) async -> [(name: Swift.String, error: Swift.String)] {
            let outcomes: [Swift.String?] = await Async.Fanout(jobs: 16).map(names) { name in
                guard let head = heads[name] else { return "the heads do not name it" }
                do throws(Fleet::Fleet.Error) {
                    try await fetch(name, at: head, into: directory, site: site)
                    return nil
                } catch {
                    return "\(error)"
                }
            }
            return zip(names, outcomes).compactMap { name, error in error.map { (name, $0) } }
        }
    }

    extension Fleet.Application.Sweep {

        package static var configuration: Command::Command.Configuration {
            .init(
                name: "sweep",
                abstract:
                    "The steps of the fleet sweep: heads, fetch, graph, plan, groups, part, lint, checks, reports, breaks, choose, package, reason, harness, push, readmes, gitignores, lint-id, claim, keep, probe, fixture, judge, alarm, settle, moved, start, harness-record, last, going, devices, macos, credential, skip, expiry, checkout, build, within, failures, database, server, reader, reuse, remember, list, outside, change and compare."
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Subcommand.Group {
                    Self.step(Heads())
                    Self.step(Fetch())
                    Self.step(Graph())
                    Self.step(Plan())
                    Self.step(Groups())
                    Self.step(Part())
                    Self.step(Lint())
                    Self.step(Checks())
                    Self.step(Reports())
                    Self.step(Breaks())
                    Self.step(Choose())
                    Self.step(Package())
                    Self.step(Reason())
                    Self.step(Harness())
                    Self.step(Push())
                    Self.step(Readmes())
                    Self.step(Gitignores())
                    Self.step(LintID())
                    Self.step(Claim())
                    Self.step(Keep())
                    Self.step(Probe())
                    Self.step(Fixture())
                    Self.step(Judge())
                    Self.step(Alarm())
                    Self.step(Settle())
                    Self.step(Moved())
                    Self.step(Start())
                    Self.step(Harness.Record())
                    Self.step(Last())
                    Self.step(Going())
                    Self.step(Devices())
                    Self.step(Macos())
                    Self.step(Credential())
                    Self.step(Skip())
                    Self.step(Expiry())
                    Self.step(Checkout())
                    Self.step(Build())
                    Self.step(Within())
                    Self.step(Failures())
                    Self.step(Database())
                    Self.step(Server())
                    Self.step(Reader())
                    Self.step(Reuse())
                    Self.step(Remember())
                    Self.step(List())
                    Self.step(Outside())
                    Self.step(Change())
                    Self.step(Compare())
                }
            }
        }
    }
#endif
