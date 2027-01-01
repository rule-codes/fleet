#if Command
    package import Command
    package import Fleet
    import Git
    import Fleet_Policy

    extension Fleet.Application {
        package struct Version: Sendable, Command::Command.`Protocol` {
            package init() {}
        }
    }

    extension Fleet.Application.Version {
        static var built: Swift.String { Fleet::Fleet.Policy.current.identity.commit?.description ?? "" }

        static var listing: Swift.String { Fleet::Fleet.Policy.current.identity.listing }
    }

    extension Fleet.Application.Version {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "version",
                abstract: "Say which commit of \(Fleet::Fleet.Policy.current.binary.repository) this rule was built from, and whether it is main's head.",
                discussion: """
                    The first line names the commit this rule was built from; rule --version prints that commit \
                    alone. The next lines ask GitHub for main's head and for the release build of this platform \
                    (\(Release.location)), and say how far behind this rule is. An installed rule follows main by \
                    itself: when a command starts, at most once in ten minutes, it reads the list of commits beside \
                    the release build of its platform, and when its own commit is in that list behind the newest, it \
                    replaces its own file with that build and runs the command again on it. A rule that runs in CI \
                    (CI=true), runs from a .build folder, or was built without a commit does not follow.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {}
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let asset = Release.asset
            let lines = Self.lines(
                built: Self.built,
                head: Release.head(),
                asset: asset,
                commits: asset.flatMap(Release.commits(of:)),
                held: Self.held(at: Self.installed(as: Swift.CommandLine.arguments.first))
            )
            for line in lines { print(line) }
        }
    }

    extension Fleet.Application.Version {
        package static func lines(
            built: Swift.String,
            head: Swift.String?,
            asset: Swift.String?,
            commits: [Swift.String]?,
            held: Swift.String?
        ) -> [Swift.String] {
            var lines = [built.isEmpty ? "rule, built without a commit" : "rule \(built)"]
            if let head {
                lines.append("main's head: \(head); this rule \(head == built ? "is" : "is not") main's head")
            } else {
                lines.append("main's head: GitHub did not answer")
            }
            if let asset {
                if let commits, let newest = commits.first {
                    let behind = commits.firstIndex(of: built)
                    let place: Swift.String =
                        if newest == built {
                            "this rule is that build"
                        } else if let behind {
                            "this rule is \(behind) \(behind == 1 ? "commit" : "commits") behind it"
                        } else {
                            "this rule's commit is not in its list: a newer or a local build"
                        }
                    lines.append("release build \(asset): \(newest); \(place)")
                } else {
                    lines.append("release build \(asset): its list of commits did not answer")
                }
            } else {
                lines.append("release build: none for this platform")
            }
            lines.append(
                held.map { "this rule does not follow main: \($0)" }
                    ?? "this rule follows main: at a start, at most once in ten minutes, it takes a newer release build"
            )
            return lines
        }
    }
#endif
