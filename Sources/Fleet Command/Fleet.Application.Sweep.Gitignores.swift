#if Command
    package import Command
    import Console
    import File_System
    import Git
    import Git_Client
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_CI_Canon
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Gitignores: Sendable, Command::Command.`Protocol` {
            package var work: Swift.String = "work"
            package var canon: Swift.String = "canon"
            package var heads: Swift.String = ""
            package var site: Swift.String = "https://github.com"
            package var run: Swift.String = ""
        }
    }

    extension Fleet.Application.Sweep.Gitignores {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "gitignores",
                abstract: "Commit to each repository's main the canonical part of the .gitignore of its class, where it differs.",
                discussion: """
                    Each repository of \(Fleet.organization), \(Fleet.forks) and \(Fleet.interfaces) that the heads name is read at its main. One \
                    whose Package.swift makes it a package, a generator, an interface or a fork gets the text of \
                    gitignore-<class>.txt of --canon up to its end line; the lines a repository holds below that line stay. \
                    A .gitignore without the end line is the repository's own and is left, and so is a fork without one. A \
                    text that would ignore a file that main tracks is left and said, so that a repository of another class \
                    loses nothing. The other organizations are left, since the class of a product is not read from its \
                    manifest. The commit starts no CI run. PUSH_TOKEN_<ORGANIZATION> is the token that pushes to an \
                    organization; without it the organization is left. The exit status is 0 when the heads and the canon \
                    could be read, 2 when not.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.canon, name: .long(.literal("canon")), placeholder: "directory", help: .init(abstract: "The folder of the gitignore-<class>.txt files (default: canon)."))
                Command::Command.Option(\.heads, name: .long(.literal("heads")), placeholder: "file", help: .init(abstract: "The sweep's heads (default: <work>/heads.json)."))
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
                Console.Output.error("rule codes sweep gitignores: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        static var organizations: Swift.Set<Swift.String> { Swift.Set(Fleet.Instance.stated([Fleet.organization, Fleet.forks, Fleet.interfaces])) }

        static func message(run: Swift.String) -> Swift.String {
            let made = "Written by `rule codes sweep gitignores` of rule \(Fleet.Application.Version.built.prefix(9)), from its canon."
            return "Write .gitignore again (generated)\n\n\(made)\n" + (run.isEmpty ? "" : "\(run)\n") + "[skip ci]"
        }

        private func commit() async throws(Fleet::Fleet.Error) {
            let work = try Fleet.Application.Conformances.absolute(self.work)
            let canon = try Fleet.Application.Conformances.absolute(self.canon)
            let heads = try Fleet.Application.Sweep.heads(self.heads.isEmpty ? "\(work)/heads.json" : self.heads)
            let push = Fleet.Application.Sweep.Push(work: work, site: site)
            await push.authorize()
            let looks = "\(work)/gitignorelooks"
            let checkouts = "\(work)/gitignorecheckouts"
            Fleet.Application.Sweep.remove(looks)
            Fleet.Application.Sweep.remove(checkouts)
            defer {
                Fleet.Application.Sweep.remove(looks)
                Fleet.Application.Sweep.remove(checkouts)
            }
            try Fleet.Application.Compose.make(work)
            var written = 0
            for (name, head) in heads.sorted(by: { $0.key < $1.key }) {
                guard Self.organizations.contains(head.owner), push.isAuthorized(for: head.owner) else { continue }
                let repository = "\(head.owner)/\(name)"
                do throws(Fleet::Fleet.Error) {
                    guard let change = try await look(name, owner: head.owner, canon: canon, into: looks) else { continue }
                    let file = "\(work)/gitignore"
                    try Fleet.Application.Compose.write(change.text, at: file)
                    let outcome = await push.push(
                        name,
                        owner: head.owner,
                        proven: change.main,
                        change: .ignore(file),
                        message: Self.message(run: run),
                        into: checkouts
                    )
                    if let commit = outcome.commit {
                        written += 1
                        print("\(repository)\twritten\t\(commit)")
                    } else {
                        print("\(repository)\tleft\t\(outcome.reason)")
                    }
                } catch {
                    print("\(repository)\tleft\t\(error)")
                }
                Fleet.Application.Sweep.remove("\(looks)/\(name)")
                Fleet.Application.Sweep.remove("\(checkouts)/\(name)")
            }
            print("gitignore files written: \(written)")
        }

        private func look(
            _ name: Swift.String,
            owner: Swift.String,
            canon: Swift.String,
            into looks: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (main: Swift.String, text: Swift.String)? {
            let main: Swift.String
            do throws(Git.Client.Error) {
                main = try Git.Client().probe("\(site)/\(owner)/\(name)", ref: Fleet.Application.Sweep.Push.main()).object.description
            } catch {
                throw .repository(Fleet.Application.Sweep.text(error))
            }
            try await Fleet.Application.Sweep.fetch(name, at: .init(sha: main, owner: owner), into: looks, site: site)
            let root = "\(looks)/\(name)"
            guard let manifest = try Self.held("\(root)/Package.swift") else { return nil }
            guard let slug = Fleet.Repository.Slug("\(owner)/\(name)") else { throw .repository("\(owner)/\(name) is no repository") }
            let kind = Fleet.CI.Canon.Gitignore.Class.of(repository: slug, manifest: manifest)
            guard [.package, .generator, .interface, .fork].contains(kind) else { return nil }
            let current = try Self.held("\(root)/.gitignore")
            if kind == .fork && current == nil { return nil }
            let source = try Fleet::Fleet.Composition.text(at: Fleet.Application.Compose.path("\(canon)/gitignore-\(kind.rawValue).txt"))
            let rule = Fleet.CI.Canon.Gitignore(source)
            guard rule.isGenerated else { throw .configuration("gitignore-\(kind.rawValue).txt has no end line") }
            guard let text = rule.written(over: current.map(Fleet.CI.Canon.Gitignore.init)) else { return nil }
            let before = try await Self.ignored(at: root)
            try Fleet.Application.Compose.write(text, at: "\(root)/.gitignore")
            let lost = try await Self.ignored(at: root).subtracting(before).sorted()
            if let first = lost.first {
                throw .repository("the \(kind.rawValue) canon would ignore \(lost.count) tracked files, such as \(first)")
            }
            return (main, text)
        }

        private static func held(_ file: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String? {
            let path = try Fleet.Application.Compose.path(file)
            guard File.System.Stat.exists(at: path) else { return nil }
            return try Fleet::Fleet.Composition.text(at: path)
        }

        private static func ignored(at root: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            let read = try await Fleet.Application.Sweep.Lint.run(["git", "-C", root, "ls-files", "-ci", "--exclude-standard"])
            guard read.code == 0 else { throw .process("cannot list the ignored files of \(root): \(read.err)") }
            return Swift.Set(read.out.split(separator: "\n").map(Swift.String.init))
        }
    }
#endif
