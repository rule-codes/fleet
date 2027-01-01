#if Command
    import File_System
    import Git
    import Git_Client
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Compose {
        @Suite struct Test {
            static func member(
                _ name: Package.Name,
                depending names: [Swift.String] = []
            )
                -> Fleet.Composition.Member
            {
                .init(
                    name: name,
                    checkout: File.Directory("/checkouts/\(name)"),
                    entries: ["Package.swift", "Sources"],
                    manifest: .init(
                        name: "\(name)",
                        toolsVersion: .init(major: 6, minor: 4, patch: 0),
                        dependencies: names.map {
                            .init(source: .fileSystem(identity: .init($0), path: "/checkouts/\($0)"))
                        },
                        targets: [.init(name: .init(_unchecked: "\(name) target"), kind: .regular)]
                    )
                )
            }

            @Test
            func
                `a member that cannot find the module of a failed member is not built; one that fails alone is red`()
            {
                let members = [
                    Self.member("atom"), Self.member("molecule", depending: ["atom"]), Self.member("other"),
                ]
                var build = Fleet.Application.Compose.Build()
                build.absorb(
                    [
                        .init(
                            member: "molecule",
                            inTests: false,
                            message:
                                "molecule/Sources/M.swift:1:8: error: Unable to resolve module dependency: 'Atom'"
                        ),
                        .init(
                            member: "atom",
                            inTests: false,
                            message: "atom/Sources/A.swift:1:21: error: cannot convert value"
                        ),
                        .init(
                            member: "other",
                            inTests: false,
                            message: "other/Sources/O.swift:1:8: error: Unable to resolve module dependency: 'Gone'"
                        ),
                    ],
                    among: members
                )
                #expect(
                    build.verdicts.map { "\($0.member) \($0.state.rawValue)" }.sorted() == [
                        "atom red", "molecule notbuilt", "other red",
                    ]
                )
                #expect(build.removed == ["atom", "molecule", "other"])
            }

            @Test func `a member whose tests fail stays, without its tests`() {
                let members = [Self.member("atom"), Self.member("molecule", depending: ["atom"])]
                var build = Fleet.Application.Compose.Build()
                build.absorb(
                    [.init(member: "atom", inTests: true, message: "atom/Tests/T.swift:1:1: error: x")],
                    among: members
                )
                #expect(build.removed.isEmpty)
                #expect(build.untested == ["atom"])
                #expect(build.kept(members).map(\.tested) == [false, true])
            }

            @Test func `xcodebuild's failed commands name one project each`() {
                let output = """
                    ** TEST BUILD FAILED **

                    The following build commands failed:
                    \tSwiftCompile normal arm64 (in target 'B' from project 'dep')
                    \tSwiftEmitModule normal arm64 Emitting\\ module\\ for\\ B (in target 'B' from project 'dep')
                    \tLd /dd/Build/Products/Debug/Tool normal (in target 'Tool' from project 'tool kit')
                    (3 failures)
                    \tSwiftCompile normal arm64 (in target 'Late' from project 'late')
                    """
                let found = Fleet.Application.Compose.failedCommands(in: output)
                #expect(found.map(\.project) == ["dep", "tool kit"])
                #expect(found.first?.command == "SwiftCompile normal arm64 (in target 'B' from project 'dep')")
            }

            @Test func `a manifest is read with a scratch path of its own, not the build folder of the checkout`() {
                let scratch = Fleet.Application.Compose.scratch(
                    of: File.Directory("/checkouts/atom"),
                    under: File.Directory("/composition")
                )
                #expect(scratch == "/composition/scratch/atom")
            }

            @Test(.hang) func `checkouts that exist are returned in the order stated, with the clones side by side`() async throws {
                let root = "/tmp/rule-compose-checkouts-\(Swift.Int.random(in: 0..<1_000_000))"
                var stated: [Swift.String] = []
                for name in ["c", "a", "b"] {
                    try Fleet.Application.Allocations.create("\(root)/\(name)")
                    stated.append("\(try Fleet.Application.Rename.resolved("\(root)/\(name)"))")
                }
                let found = try await Fleet.Application.Compose.checkouts(of: stated, under: File.Directory(File.Path(root)))
                #expect(found.map { "\($0.path)" } == stated)
                #expect(Fleet.Application.Compose.clones > 1)
            }

            @Test(.hang) func `a repository given as its folder and as its name is named as given twice`() async throws {
                let root = "/tmp/rule-compose-twice-\(Swift.Int.random(in: 0..<1_000_000))"
                try Fleet.Application.Allocations.create("\(root)/checkouts/atom")
                let error = await #expect(throws: Fleet.Error.self) {
                    _ = try await Fleet.Application.Compose.checkouts(
                        of: ["\(root)/checkouts/atom", "atom"],
                        under: File.Directory(File.Path(root))
                    )
                }
                guard case .configuration(let message) = error else {
                    Issue.record("\(error.map { "\($0)" } ?? "no error") is not a configuration error")
                    return
                }
                #expect(message.hasPrefix("atom is given twice: as \(root)/checkouts/atom and as atom"))
            }

            static func checkout(_ path: Swift.String, of origin: Swift.String) throws {
                let checkout = try Fleet.Application.Compose.path(path)
                try Git.Client().initialize(at: checkout, worktree: .created)
                try Fleet.Repository.Test.run(["remote", "add", "origin", origin], at: checkout)
            }

            @Test(arguments: ["apple-swift-nio", "swift-nio"])
            func `a folder of the original is not the fork that an address names, and a folder of the fork is`(name: Swift.String) throws {
                let root = "/tmp/rule-compose-original-\(Swift.Int.random(in: 0..<1_000_000))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Compose.make(root)
                try Self.checkout("\(root)/original", of: "https://github.com/apple/swift-nio")
                try Self.checkout("\(root)/fork", of: "https://github.com/rule-forks/\(name)")
                let address = "https://github.com/rule-forks/\(name)"
                #expect(Fleet.Application.Compose.isOriginal("\(root)/original", for: address))
                #expect(!Fleet.Application.Compose.isOriginal("\(root)/fork", for: address))
                #expect(!Fleet.Application.Compose.isOriginal("\(root)/original", for: nil))
                #expect(!Fleet.Application.Compose.isOriginal("\(root)/original", for: "https://github.com/rule-codes/nio"))
            }

            @Test func `a list that gives the original where a member takes the fork of the same name is named`() throws {
                let root = "/tmp/rule-compose-named-\(Swift.Int.random(in: 0..<1_000_000))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Compose.make(root)
                try Self.checkout("\(root)/original", of: "https://github.com/apple/swift-nio")
                try Self.checkout("\(root)/fork", of: "https://github.com/rule-forks/swift-nio")
                try Fleet.Application.Compose.make("\(root)/server")
                try Fleet.Application.Compose.write(
                    """
                    // swift-tools-version: 6.4

                    import PackageDescription

                    let package = Package(
                        name: "server",
                        dependencies: [.package(url: "https://github.com/rule-forks/swift-nio", branch: "main")],
                        targets: [.target(name: "Server")]
                    )

                    """,
                    at: "\(root)/server/Package.swift"
                )
                let user = try Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path("\(root)/server")))
                var nio = Self.member("swift-nio")
                nio.checkout = File.Directory(try Fleet.Application.Compose.path("\(root)/original"))
                let lines = Fleet.Application.Compose.originals(among: [nio, user])
                #expect(lines.count == 1)
                #expect(lines.first?.contains("is a checkout of apple/swift-nio, and server takes rule-forks/swift-nio") == true)
                nio.checkout = File.Directory(try Fleet.Application.Compose.path("\(root)/fork"))
                #expect(Fleet.Application.Compose.originals(among: [nio, user]).isEmpty)
            }

            @Test(.hang) func `a manifest is read while another build holds the build folder of the checkout`() async throws {
                let root = "/tmp/rule-compose-scratch-\(Swift.Int.random(in: 0..<1_000_000))"
                let checkout = "\(root)/gate"
                try Fleet.Application.Allocations.create("\(checkout)/Sources/Gate")
                let manifest = """
                    // swift-tools-version: 6.4

                    import PackageDescription

                    let package = Package(
                        name: "gate",
                        products: [.library(name: "Gate", targets: ["Gate"])],
                        targets: [.target(name: "Gate")]
                    )

                    """
                try Fleet.Application.Rename.write(manifest, to: Fleet.Application.Compose.path("\(checkout)/Package.swift"))
                try Fleet.Application.Allocations.create("\(checkout)/.build")
                let directory = File.Directory(try Fleet.Application.Compose.path(checkout))
                let scratch = Fleet.Application.Compose.scratch(of: directory, under: File.Directory(try Fleet.Application.Compose.path(root)))
                let member = try Fleet.Composition.Member(checkout: directory, scratch: scratch)
                #expect("\(member.manifest.name)" == "gate")
            }

            @Test(.hang) func `a manifest that did not change is read from the manifests folder of the composition`() throws {
                let root = "/tmp/rule-compose-cache-\(Swift.Int.random(in: 0..<1_000_000))"
                let checkout = "\(root)/gate"
                try Fleet.Application.Allocations.create("\(checkout)/Sources/Gate")
                let manifest = """
                    // swift-tools-version: 6.4

                    import PackageDescription

                    let package = Package(name: "gate", targets: [.target(name: "Gate")])

                    """
                try Fleet.Application.Rename.write(manifest, to: Fleet.Application.Compose.path("\(checkout)/Package.swift"))
                let directory = File.Directory(try Fleet.Application.Compose.path(checkout))
                let under = File.Directory(try Fleet.Application.Compose.path(root))
                let scratch = Fleet.Application.Compose.scratch(of: directory, under: under)
                let cache = Fleet.Application.Compose.manifests(under: under)
                let first = try Fleet.Composition.Member(checkout: directory, scratch: scratch, cache: cache)
                let stored = try File.Directory.Contents.list(at: cache)
                let second = try Fleet.Composition.Member(checkout: directory, scratch: scratch, cache: cache)
                #expect(stored.count == 1)
                #expect(first.manifest == second.manifest)
            }
        }
    }

    extension Fleet.Application.Compose.Test {
        @Test
        func `a round's weights are read once, and nothing is deleted while the build runs`() throws {
            let folder = "/tmp/rule-compose-weights-\(Swift.Int.random(in: 0..<1_000_000))"
            try Fleet.Application.Allocations.create("\(folder)/unreadable.json")
            try Fleet.Application.Rename.write(
                #"{"time.swift-frontend.Lens-Lens.swift.wall": 1, "time.swift-frontend.Lens-Lens.swift.user": 2}"#,
                to: Fleet.Application.Compose.path("\(folder)/first.json")
            )
            var counted: Swift.Set<Swift.String> = []
            let first = Fleet.Application.Compose.measured(in: folder, counted: &counted)
            let second = Fleet.Application.Compose.measured(in: folder, counted: &counted)
            #expect(first == [.init(module: "Lens", milliseconds: 2000)])
            #expect(second.isEmpty)
            let left = try Fleet.Application.Sweep.Graph.entries(of: folder).sorted()
            #expect(left == ["first.json", "unreadable.json"])
        }

        @Test
        func `a member whose manifest is refused is left out and named, and the others stay`() {
            let members = [Self.member("alpha"), Self.member("beta", depending: ["alpha"]), Self.member("gamma")]
            var build = Fleet.Application.Compose.Build()
            let text = "error: 'alpha': library product 'alpha (sources)' should not contain executable targets (it has 'Tool')"
            let refused = build.refuse(in: text, among: members)
            let again = build.refuse(in: text, among: members)
            #expect(refused)
            #expect(!again)
            #expect(build.kept(members).map(\.name) == ["gamma"])
            #expect(build.verdicts.map(\.member) == ["alpha", "beta"])
        }

        static func fork(_ name: Package.Name) -> Fleet.Composition.Member {
            var member = Self.member(name)
            member.forked = true
            return member
        }

        @Test
        func `of two packages with one target name the fork is left out, and the others stay`() {
            let members = [Self.fork("apple-swift-nio-http2"), Self.fork("apple-swift-nio-extras")]
            var build = Fleet.Application.Compose.Build()
            let text = "error: multiple packages ('apple-swift-nio-http2', 'swift-nio-http2') declare targets with a conflicting name: 'NIOHTTP2’; target names need to be unique"
            let left = build.part(in: text, among: members)
            #expect(left)
            #expect(build.kept(members).map(\.name) == ["apple-swift-nio-extras"])
            #expect(build.verdicts.allSatisfy { $0.detail.hasPrefix(Fleet.Application.Compose.apart) })
        }

        @Test
        func `of two members whose versions exclude each other the fork is left out`() {
            let members = [Self.member("product"), Self.fork("vapor-vapor")]
            var build = Fleet.Application.Compose.Build()
            let text =
                "error: Dependencies could not be resolved because 'product' depends on 'swift-syntax' 604.0.0..<605.0.0 and 'vapor-vapor' depends on 'swift-syntax' 602.0.0..<603.0.0."
            let left = build.part(in: text, among: members)
            #expect(left)
            #expect(build.kept(members).map(\.name) == ["product"])
        }

        @Test
        func `a fork leaves where another package takes its original, and the last tested one stays`() {
            let members = [Self.member("json"), Self.fork("swift-log")]
            let manifest =
                #".package(url: "https://github.com/apple/swift-log.git", from: "1.0.0"), .package(url: "https://github.com/rule-codes/json", branch: "main")"#
            var build = Fleet.Application.Compose.Build()
            let left = build.part(beside: [manifest], among: members)
            #expect(left)
            #expect(build.kept(members).map(\.name) == ["json"])
            var alone = Fleet.Application.Compose.Build()
            let none = alone.part(beside: [manifest], among: [Self.fork("swift-log")])
            #expect(!none)
        }

        @Test
        func `an original that another takes by its upstream address is built apart, and the others keep their results`() {
            let members = [
                Self.fork("pointfreeco-swift-issue-reporting"), Self.fork("pointfreeco-swift-custom-dump"), Self.fork("swift-log"),
            ]
            let taking = #".package(url: "https://github.com/pointfreeco/swift-issue-reporting", from: "1.2.2")"#
            var build = Fleet.Application.Compose.Build()
            let left = build.part(beside: [taking], among: members)
            #expect(left)
            #expect(build.kept(members).map(\.name) == ["pointfreeco-swift-custom-dump", "swift-log"])
            #expect(build.verdicts.map(\.member) == ["pointfreeco-swift-issue-reporting"])
            #expect(build.verdicts.allSatisfy { $0.detail.hasPrefix(Fleet.Application.Compose.apart) })
        }

        #if !os(Windows)
            @Test(.hang)
            func `the tests of a suite that extends the library's type are chosen with the package's own`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-compose-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-compose-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                let products = "\(work)/.build/out/Products/Debug-linux"
                let runner = "\(products)/slug-composed-test-runner"
                try Fleet.Application.Compose.make(products)
                try Fleet.Application.Compose.write("#!/bin/sh\necho 'Slug.Slug/Test/`a slug folds`()'\necho 'Slug_Tests.Other/`b`()'\n", at: "\(work)/runner.sh")
                _ = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "cp \"$0\" \"$1\" && chmod +x \"$1\"", "\(work)/runner.sh", runner])

                let listed = try await Fleet.Application.Compose().listed(
                    by: "\(Self.member("slug").suite)",
                    in: File.Directory(File.Path(work)),
                    log: "\(work)/list.txt",
                    timeout: .seconds(60)
                )
                #expect(listed == ["Slug.Slug/Test/`a slug folds`()", "Slug_Tests.Other/`b`()"])
                let modules = ["Slug_Tests"]
                let keys = Fleet.Application.Sweep.Part.Run.keys(modules, listed: listed, among: Swift.Set(modules))
                let filter = try Regex(Fleet.Application.Sweep.Part.Run.filters(keys, listed: listed, limit: 64_000).joined())
                #expect(listed.allSatisfy { $0.firstMatch(of: filter) != nil })
                #expect("Slugs.Slug/Test/`c`()".firstMatch(of: filter) == nil)
            }

            #if os(macOS)
                @Test(.hang, .bug("https://github.com/rule-codes/Issues/issues/442"))
                func `a built test bundle lists a suite that extends the library's type`() async throws {
                    let folder = "/tmp/rule-bundle-\(Swift.Int.random(in: 0..<1_000_000_000))"
                    defer { Fleet.Application.Sweep.remove(folder) }
                    try Fleet.Application.Compose.make("\(folder)/Sources/Lens")
                    try Fleet.Application.Compose.make("\(folder)/Tests/Lens Tests")
                    try Fleet.Application.Compose.write(
                        """
                        // swift-tools-version: 6.2
                        import PackageDescription
                        let package = Package(
                            name: "lens",
                            targets: [
                                .target(name: "Lens"),
                                .testTarget(name: "Lens Tests", dependencies: ["Lens"]),
                            ]
                        )

                        """,
                        at: "\(folder)/Package.swift"
                    )
                    try Fleet.Application.Compose.write("public enum Lens {}\n", at: "\(folder)/Sources/Lens/Lens.swift")
                    try Fleet.Application.Compose.write(
                        "import Lens\nimport Testing\nextension Lens {\n    @Suite struct Test {\n        @Test func focuses() {}\n    }\n}\n",
                        at: "\(folder)/Tests/Lens Tests/Lens Tests.swift"
                    )
                    let end = Swift.ContinuousClock.now.advanced(by: .seconds(480))
                    let built = try await Fleet.Application.Sweep.step(["xcrun", "swift", "build", "--build-tests", "--package-path", folder], until: end)
                    try #require(built.code == 0, "\(built.out)\(built.err)")
                    let products = "\(folder)/.build/out/Products/Debug"
                    let bundles = try Fleet.Application.Sweep.Graph.entries(of: products).filter { $0.hasSuffix(".xctest") }
                    let bundle = try #require(bundles.first, "no test bundle in \(products)")

                    let listed = try await Fleet.Application.Compose().listed(
                        by: Swift.String(bundle.dropLast(".xctest".count)),
                        in: File.Directory(try Fleet.Application.Compose.path(folder)),
                        log: "\(folder)/list.txt",
                        timeout: .seconds(120)
                    )
                    #expect(listed.contains { $0.contains("Lens") && $0.contains("focuses()") }, "\(bundles) \(listed)")
                    #expect(listed.allSatisfy { !$0.hasPrefix("Lens_Tests.") }, "\(listed)")
                }
            #endif

            @Test(.hang, arguments: [true, false])
            func `the event files of each test process keep a quiet run going, and are gathered when it is ended`(goesOn: Swift.Bool) async throws {
                let folder = "/tmp/rule-watchdog-\(Swift.Int.random(in: 0..<1_000_000_000))"
                defer { Fleet.Application.Sweep.remove(folder) }
                let streams = "\(folder)/swiftpm-test-output-.a"
                try Fleet.Application.Compose.make(streams)
                let writes = #"echo one >> "$2"; "#
                let body = goesOn ? "for i in 1 2 3 4 5 6 7 8; do \(writes)sleep 1; done" : "\(writes)sleep 100"
                let run = try await Fleet.Application.Compose().run(
                    ["/bin/sh", "-c", #"/bin/sh -c "$0" sh --event-stream-output-path "$1"; true"#, body, "\(streams)/event-stream-0-A.jsonl"],
                    shown: "a test process that writes events",
                    in: File.Directory(try Fleet.Application.Compose.path(folder)),
                    log: "\(folder)/log",
                    silence: .seconds(4),
                    watching: "\(folder)/log.events"
                )
                #expect((run.status == .exited(code: 0)) == goesOn)
                #expect(run.text.contains(Fleet.Application.Compose.silent) != goesOn)
                #expect((Fleet.CI.Command.text(atPath: "\(folder)/log.events")?.contains("one") ?? false) != goesOn)
            }

            @Test(.hang)
            func `a command that cannot be started is an error of the process, under the name it is shown by`() async throws {
                let folder = "/tmp/rule-watchdog-\(Swift.Int.random(in: 0..<1_000_000_000))"
                defer { Fleet.Application.Sweep.remove(folder) }
                try Fleet.Application.Compose.make(folder)
                let missing = File.Directory(try Fleet.Application.Compose.path("\(folder)/missing"))
                let error = await #expect(throws: Fleet.Error.self) {
                    _ = try await Fleet.Application.Compose().run(["true"], shown: "a step", in: missing, log: "\(folder)/log")
                }
                #expect("\(error.map { "\($0)" } ?? "")".hasPrefix("cannot run a step: "), "\(String(describing: error))")
            }

            @Test(.hang)
            func `the time limit of a run is kept where each look at its log takes long`() async throws {
                let folder = "/tmp/rule-watchdog-\(Swift.Int.random(in: 0..<1_000_000_000))"
                defer { Fleet.Application.Sweep.remove(folder) }
                try Fleet.Application.Compose.make(folder)
                try Script.install("#!/bin/sh\nsleep 4\n", at: "\(folder)/ls")
                let run = try await Fleet.Application.Sweep.Lint.run([
                    "/bin/sh", "-c", #"PATH="$1:$PATH"; export PATH; exec /bin/sh -c "$0" "$1/log" 900 4 "" /bin/sh -c 'sleep 9; echo finished'"#,
                    Fleet.Application.Compose.watchdog, folder,
                ])
                let log = try #require(Fleet.CI.Command.text(atPath: "\(folder)/log"))
                #expect(run.code != 0)
                #expect(log.contains("\(Fleet.Application.Compose.expired)4 s reached") && !log.contains("finished"), "\(log)")
            }

            @Test(.hang, arguments: [0, 1, 69])
            func `a repository's tests run by its own runner, with no filter by a module's name`(testing: Swift.Int) async throws {
                let folder = "/tmp/rule-runner-\(Swift.Int.random(in: 0..<1_000_000_000))"
                defer { Fleet.Application.Sweep.remove(folder) }
                let products = "\(folder)/.build/out/Products/Debug-linux-x86_64"
                try Fleet.Application.Compose.make(products)
                let suite = Fleet.Composition.Member.suite(of: "lens")
                let runner = "\(products)/\(suite)-test-runner"
                try Fleet.Application.Compose.write("#!/bin/sh\necho \"ran:$*\"\n[ $# = 0 ] && exit 0\nexit \(testing)\n", at: "\(folder)/runner.sh")
                let copied = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "cp \"$1\" \"$2\" && chmod +x \"$2\"", "sh", "\(folder)/runner.sh", runner])
                #expect(copied.code == 0, "\(copied.err)")
                let run = try await Fleet.Application.Compose().tests(
                    of: suite,
                    in: File.Directory(try Fleet.Application.Compose.path(folder)),
                    log: "\(folder)/log",
                    seconds: 30
                )
                #expect(run.text == "ran:\nran:--testing-library swift-testing\n")
                #expect(run.status == .exited(code: testing == 1 ? 1 : 0))
            }
        #endif
    }
#endif
