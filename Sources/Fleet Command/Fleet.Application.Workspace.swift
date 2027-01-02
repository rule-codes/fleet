#if Command
    import Fleet_Fanout
    import Async_Fanout
    package import Command
    import Console
    import Environment
    import File_System
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition

    extension Fleet.Application {
        package struct Workspace: Sendable, Command::Command.`Protocol` {
            package var workspace: Swift.String
            package var only: [Swift.String]
            package var derived: Swift.String
            package var into: Swift.String

            package init(workspace: Swift.String = "", only: [Swift.String] = [], derived: Swift.String = "", into: Swift.String = "") {
                self.workspace = workspace
                self.only = only
                self.derived = derived
                self.into = into
            }
        }
    }

    extension Fleet.Application.Workspace {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "workspace",
                abstract: "Write an Xcode workspace's members and its one scheme from the checkouts beside it.",
                discussion: """
                    Run it when a repository or a target comes, goes or is renamed. It reads workspace.json in the \
                    <name>.xcworkspace folder and writes contents.xcworkspacedata and the shared scheme <name>. Every path is \
                    from the folder that holds the workspace. Each of "groups" lists the repositories with a Package.swift \
                    under its "folders", by name; with "isBeside" those directly beside the workspace; then its \
                    "members". A member without a Package.swift is left out, and so is a repository "omitted" names, \
                    with the reason in "why". The scheme builds each library and executable target, each executable \
                    product of a group with "isLinked", the "executables" and the app of each of "hosts" (an Xcode \
                    project and the name of its scheme and target). It runs in the configuration "run". It tests each \
                    test target but two kinds: one whose every test sits behind a trait that nothing here asks for, \
                    because it holds no test here, and one that "uncompiled" names with the trait it needs. What is \
                    asked for is read from the members' manifests and from those of the packages Xcode last resolved \
                    for the workspace. It builds nothing, and leaves a file that does not change alone, because Xcode \
                    reloads a workspace whose file has a new date. The exit status is 0, or 2 when something could not \
                    be read or written.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option<Self, Swift.String>.Many(
                    \.only,
                    name: .long(.literal("member")),
                    placeholder: "path",
                    help: .init(abstract: "Hold this package only, and others that are named so, in the last group. Repeat it.")
                )
                Command::Command.Option(
                    \.derived,
                    name: .long(.literal("derived-data")),
                    placeholder: "directory",
                    help: .init(abstract: "Xcode's derived data (default: ~/Library/Developer/Xcode/DerivedData).")
                )
                Command::Command.Option(
                    \.into,
                    name: .long(.literal("into")),
                    placeholder: "directory",
                    help: .init(abstract: "Write the files into this folder and leave the workspace alone.")
                )
                Command::Command.Positional<Self, Swift.String>(
                    \.workspace,
                    name: "workspace",
                    placeholder: "workspace",
                    help: .init(abstract: "The .xcworkspace folder.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let outcome = try await written()
                for note in outcome.notes { Console.Output.error("rule codes workspace: \(note)\n") }
                print("\(outcome.members) members, \(outcome.builds) build entries, \(outcome.tests) test targets")
                for file in outcome.files { print("written: \(file)") }
            } catch {
                Console.Output.error("rule codes workspace: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        func written() async throws(Fleet::Fleet.Error) -> Outcome {
            let (only, folder) = (only, try Fleet.Application.Rename.resolved(workspace))
            guard let last = "\(folder)".split(separator: "/").last, last.hasSuffix(".xcworkspace") else {
                throw .configuration("\(workspace) is not an .xcworkspace folder")
            }
            let name = Swift.String(last.dropLast(".xcworkspace".count))
            let root = Swift.String("\(folder)".dropLast(last.count + 1))
            let target = into.isEmpty ? "\(folder)" : into
            let derived = derived.isEmpty ? "\(Environment.read("HOME") ?? "")/Library/Developer/Xcode/DerivedData" : derived
            let (settings, groups) = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                let settings = try Fleet::Fleet.Composition.Workspace.Settings(at: try Fleet.Application.Compose.path("\(folder)/workspace.json"))
                return (settings, try Fleet::Fleet.Composition.Workspace.Group.groups(settings, only: only, root: root))
            }
            var outcome = Outcome()
            var members: [Swift.String: Fleet::Fleet.Composition.Member] = [:]
            let locations = groups.flatMap(\.locations)
            for (location, member) in zip(locations, await Self.members(at: locations.map { "\(root)/\($0)" })) {
                switch member {
                case .success(let member): members[location] = member
                case .failure(let error): throw error
                }
            }
            let resolved = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Self.resolved(name, in: derived) }
            if resolved == nil {
                outcome.notes.append("no resolution of \(name) in \(derived): only the members' asks for traits are read")
            }
            var fetched: [Fleet::Fleet.Composition.Member] = []
            for result in await Self.members(at: resolved ?? []) {
                switch result {
                case .success(let member): fetched.append(member)
                case .failure(let error): outcome.notes.append("its asks for traits are not read: \(error)")
                }
            }
            let (read, others) = (members, fetched)
            let files: [Swift.String]
            let made: Fleet::Fleet.Composition.Workspace
            (made, files) = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                let made = try Fleet::Fleet.Composition.Workspace(settings, groups: groups, members: read, fetched: others, root: root)
                let schemes = "\(target)/xcshareddata/xcschemes"
                try Fleet.Application.Compose.make(schemes)
                var files: [Swift.String] = []
                for (file, text) in [("\(target)/contents.xcworkspacedata", made.contents), ("\(schemes)/\(name).xcscheme", made.scheme)] {
                    let path = try Fleet.Application.Compose.path(file)
                    if File.System.Stat.exists(at: path), try Fleet::Fleet.Composition.text(at: path) == text { continue }
                    try Fleet.Application.Compose.write(text, at: file)
                    files.append(file)
                }
                return (made, files)
            }
            outcome.members = made.groups.flatMap(\.locations).count
            outcome.builds = made.builds.count
            outcome.tests = made.tests.count
            outcome.files = files
            return outcome
        }

        static func members(at checkouts: [Swift.String]) async -> [Swift.Result<Fleet::Fleet.Composition.Member, Fleet::Fleet.Error>] {
            let base = "\(Environment.read("TMPDIR") ?? "/tmp")/\(Fleet.organization)-workspace"
            return await Async.Fanout().map(checkouts) { checkout in
                do throws(Fleet::Fleet.Error) {
                    return .success(
                        try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                            let under = File.Directory(try Fleet.Application.Compose.path(base))
                            let directory = File.Directory(try Fleet.Application.Compose.path(checkout))
                            return try Fleet::Fleet.Composition.Member(
                                checkout: directory,
                                scratch: Fleet.Application.Compose.scratch(of: directory, under: under),
                                cache: Fleet.Application.Compose.manifests(under: under)
                            )
                        }
                    )
                } catch {
                    return .failure(error)
                }
            }
        }

        static func resolved(_ name: Swift.String, in derived: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String]? {
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(derived)) else { return nil }
            var found: [Swift.String]?
            for entry in try Fleet.Application.Sweep.Graph.entries(of: derived).sorted() where entry.hasPrefix("\(name)-") {
                let folder = "\(derived)/\(entry)/SourcePackages"
                let state = try Fleet.Application.Compose.path("\(folder)/workspace-state.json")
                guard File.System.Stat.exists(at: state) else { continue }
                let text = try Fleet::Fleet.Composition.text(at: state)
                let json: JSON
                do throws(JSON.Error) {
                    json = try JSON.parse(text)
                } catch {
                    throw .configuration("\(state) is not JSON: \(error)")
                }
                var checkouts = found ?? []
                for dependency in json["object"]["dependencies"].array ?? [] {
                    guard let subpath = Swift.String(dependency["subpath"] as JSON?) else { continue }
                    let checkout = "\(folder)/checkouts/\(subpath)"
                    if File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(checkout)/Package.swift")) { checkouts.append(checkout) }
                }
                found = checkouts
            }
            return found
        }
    }
#endif
