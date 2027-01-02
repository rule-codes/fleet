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
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        // UNFROZEN: the command will gain options.
        @Memberwise
        package struct Package: Sendable, Command::Command.`Protocol` {
            package var platform: Swift.String = "embedded"
            package var part: Swift.String = ""
            package var work: Swift.String = "work"
            package var deadline: Swift.Int = 19200
            package var started: Swift.Int = 0
            package var flags: [Swift.String] = []
            package var scratch: Swift.String = ""
            package var image: Swift.String = ""
            package var container: Swift.String = ""
            package var seccomp: Swift.String = ""
        }
    }

    extension Fleet.Application.Sweep.Package {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "package",
                abstract: "Build the packages of one group of a daily sweep, each on its own, from nothing.",
                discussion: """
                    The work directory holds plan.json, heads.json and graph.json. <platform> is windows (every trait \
                    on, build and tests, and a package's second package of tests under Tests), linux-default (the \
                    same on Linux with no trait flag: each package with its own default traits, so that each \
                    dependency gets only the traits the manifests ask for), fetch (on Linux, each package as a new user \
                    takes it: a new project with the lines of the package's README in its release form, which takes it by \
                    version, imports each product the README names and builds, without a pin file; a project that asks for a \
                    version that does not exist must be refused first, and the packages that passed must resolve \
                    in one project, or the group gives no green), embedded (a build in \
                    Embedded Swift of the target embedded-target: names, or else of every library target that can be \
                    freestanding: not an integration, test support, a macro, one that links swift-syntax or one whose \
                    sources import Testing or XCTest), built first in release for Embedded WebAssembly \
                    with the released toolchain that rule codes shader names (installed under <work>/released where \
                    swift on the PATH is another), a red of which names that toolchain, then in debug with swift on \
                    the PATH, and then each executable target whose name ends in Embedded Tests, \
                    the package's Embedded test program: built in Embedded Swift and run, it passes when it exits with \
                    status 0, and the green line counts the programs in tests and their seconds in test_seconds; or ios, \
                    tvos, watchos or visionos, on macOS with Xcode (a build of the package's scheme, <package>-Package \
                    where Xcode makes one, for a generic device of that platform with xcodebuild, and no tests). Some of these four joined by \
                    commas share one resolve and one folder of build products for each package, so what a macro needs on \
                    the Mac is built once; each platform keeps its own verdict, and its lines go to <work>/<platform>/ in \
                    place of <work>/. Each --flag is then one more argument for xcodebuild. The Embedded flag comes from a toolset on SwiftPM's native build \
                    system, which gives it to the package's targets and not to macros. Every repository of the \
                    organization a package depends on comes from a checkout at the sweep's head: each root's mirrors \
                    point SwiftPM at those checkouts, and a resolved checkout at any other commit makes the package \
                    notrun. On windows a fork whose tests do not compile, in files that are byte for byte those of its original at the \
                    baseline census states, is green as built and not tested, with that ground, where the original, built beside it, \
                    does not build or gives the same errors; an error in the fork's sources or in a file the fork wrote stays \
                    red. It writes one line for each package to <work>/results.jsonl and a copy named for the \
                    group, <work>/timing.json and its copy, and <work>/toolchain-<group>.json. States: green, red, \
                    notbuilt (the first error is in a package it depends on) and notrun (a fetch, a resolve that needs \
                    the network, a tool that crashed twice, a time limit, or the group's own deadline). No build or test \
                    step runs past the deadline: a step it stops is notrun. With --container, the group runs in that \
                    Docker image (with libsqlite3-dev and curl) at the same paths, with --image the image's digest unless given, and \
                    what it writes belongs to the user that runs the command. The exit status \
                    is 0 when the results are written, 2 when the work directory could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.deadline, name: .long(.literal("deadline")), placeholder: "seconds", help: .init(abstract: "The seconds the group may take (default: 19200)."))
                Command::Command.Option(
                    \.started,
                    name: .long(.literal("started")),
                    placeholder: "seconds",
                    help: .init(abstract: "When the job started, in seconds since 1970: --deadline counts from then (default: from now).")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.flags,
                    name: .long(.literal("flag")),
                    placeholder: "flag",
                    help: .init(abstract: "One more flag for swift build and swift test, or for xcodebuild. Repeat it.")
                )
                Command::Command.Option(\.scratch, name: .long(.literal("scratch")), placeholder: "directory", help: .init(abstract: "The build folder (default: <work>/scratch)."))
                Command::Command.Option(\.image, name: .long(.literal("image")), placeholder: "name", help: .init(abstract: "The image or machine the group runs on, for its toolchain line."))
                Command::Command.Option(
                    \.container,
                    name: .long(.literal("container")),
                    placeholder: "image",
                    help: .init(abstract: "On Linux, run in this Docker image, with the working folder at its own path (default: here).")
                )
                Command::Command.Option(
                    \.seccomp,
                    name: .long(.literal("seccomp")),
                    placeholder: "file",
                    help: .init(abstract: "With --container, the seccomp profile of the container (default: Docker's).")
                )
                Command::Command.Positional<Self, Swift.String>(
                    \.platform,
                    name: "platform",
                    placeholder: "windows|linux-default|fetch|embedded|ios,tvos,watchos,visionos",
                    help: .init(abstract: "The platform of the sweep.")
                )
                Command::Command.Positional<Self, Swift.String>(\.part, name: "group", placeholder: "group", help: .init(abstract: "The id of the group, as plan.json names it."))
            }
        }

        package func left(now: Swift.Int) -> Swift.Int {
            guard started > 0 else { return deadline }
            let (left, isLess) = deadline.subtractingReportingOverflow(Swift.max(now, started) - started)
            return isLess ? .min : left
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            if !container.isEmpty {
                let container = Fleet.Application.Sweep.Container(image: container, seccomp: seccomp)
                do throws(Fleet::Fleet.Error) {
                    Process.Exit.normal(try await container.run(CommandLine.arguments))
                } catch {
                    Console.Output.error("rule codes sweep package: \(error)\n")
                    Process.Exit.normal(2)
                }
            }
            do throws(Fleet::Fleet.Error) {
                guard ["windows", Fleet::Fleet.Sweep.defaults, Fleet::Fleet.Sweep.fetch, "embedded"].contains(platform) || !Fleet::Fleet.Sweep.Device.named(platform).isEmpty else {
                    throw .configuration(
                        "<platform> is windows, \(Fleet::Fleet.Sweep.defaults), \(Fleet::Fleet.Sweep.fetch), embedded, or ios, tvos, watchos and visionos, one or some joined by commas, not \(platform)"
                    )
                }
                var run = try Run(self)
                try await run.go()
            } catch {
                Console.Output.error("rule codes sweep package: \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }
#endif
