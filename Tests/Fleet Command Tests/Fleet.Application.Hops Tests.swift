#if Command
    import Fleet_Command_Test_Support
    import Command
    import Foundation
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Test
    func `a counted hop suite is release-only and reads hops`() {
        let counted = """
            #if !os(Windows) && !DEBUG
                extension Kernel.Event.Actor {
                    @Suite(.serialized)
                    struct Performance {}
                }
                let lent = actor.hops.subtract.saturating(before)
            #endif
            """
        #expect(Fleet.Application.Hops.isCountedSuite(counted))
        #expect(Fleet.Application.Allocations.suite(in: counted) == "Performance")
        #expect(!Fleet.Application.Hops.isCountedSuite("#if !os(Windows)\nlet x = actor.hops\n#endif\n"))
        #expect(!Fleet.Application.Hops.isCountedSuite("#if !DEBUG\nlet x = 1\n#endif\n"))
        #expect(!Fleet.Application.Hops.isCountedSuite("#if DEBUG\nlet x = actor.hops\n#endif\n"))
        #expect(!Fleet.Application.Hops.isCountedSuite("let x = actor.hops // !DEBUG\n"))
        #expect(!Fleet.Application.Hops.isCountedSuite("\n"))
    }

    @Test
    func `a missing hop suite is named as such, and other verdicts keep their line`() {
        #expect(Fleet.Application.Hops.line(.noSuite).contains("counted hop suite"))
        #expect(Fleet.Application.Hops.line(.pass(tests: 2)) == Fleet.Application.Allocations.Verdict.pass(tests: 2).line)
    }

    @Test
    func `hops takes --lines and --check`() throws {
        let command = try Command.parse(Fleet.Application.Hops.self, from: ["--lines", "--check"], initial: .init())
        #expect(command.lines)
        #expect(command.check)
        #expect(!command.all)
    }

    @Test
    func `hops takes --json`() throws {
        let command = try Command.parse(Fleet.Application.Hops.self, from: ["--json"], initial: .init())
        #expect(command.json)
    }

    #if !os(Windows)
        extension Fleet.Application.Hops {
            @Suite struct Test {
                static let swift = """
                    case "$*" in
                      *dump-package*) cat "$ANSWERS/dump";;
                      "build "*) echo "error: no actor" >&2; exit "$(cat "$ANSWERS/build")";;
                      "test "*) cat "$ANSWERS/test"; exit "$(cat "$ANSWERS/tested")";;
                    esac
                    """

                private static func stage() throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("swift", Self.swift)
                    try stage.write(
                        #"{"name": "kit", "dependencies": [], "toolsVersion": {"_version": "6.0.0"}, "targets": "#
                            + #"[{"name": "Kit", "type": "regular", "dependencies": [], "exclude": [], "packageAccess": true, "resources": [], "settings": []}]}"#,
                        to: "answers/dump"
                    )
                    try stage.write("let package = Package(name: \"kit\")", to: "kit/Package.swift")
                    return stage
                }

                private static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(["hops"] + options, exit: code, in: "kit", environment: ["ANSWERS": "\(stage.root)/answers"])
                }

                @Test(.hang)
                func `the hop check passes when counted tests ran, and fails without a suite, a build or a held count`() async throws {
                    let stage = try Self.stage()
                    #expect(try await Self.run(stage, "--check", exit: 1).out == "fail: no counted hop suite (a test file guarded by `!DEBUG` that reads `.hops`)\n")
                    try stage.write("#if !DEBUG\n@Suite struct Counted {}\nlet lent = actor.hops\n#endif\n", to: "kit/Tests/Kit Tests/Hops.swift")
                    try stage.write("Test \"a\" passed after 0.1 seconds.\nTest \"b\" passed after 0.1 seconds.\n", to: "answers/test")
                    for (built, tested, code, verdict) in [("0", "0", 0, Fleet.Application.Allocations.Verdict.pass(tests: 2)), ("1", "0", 1, .buildFails), ("0", "1", 1, .testsFail)]
                        as [(Swift.String, Swift.String, Swift.Int32, _)]
                    {
                        try stage.write(built, to: "answers/build")
                        try stage.write(tested, to: "answers/tested")
                        #expect(try await Self.run(stage, "--check", exit: code).out == verdict.line + "\n")
                    }
                    let calls = try stage.calls
                    #expect(calls.contains("swift build -c release --build-tests -Xswiftc -enable-testing"))
                    #expect(calls.contains("swift test -c release -Xswiftc -enable-testing --skip-build --filter Counted"))
                }

                @Test(.hang)
                func `a current directory that is gone cannot be read`() async throws {
                    let stage = try Self.stage()
                    let ended = await #expect(processExitsWith: .exitCode(2), observing: [\.standardErrorContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Compose.make("\(root)/gone")
                            try #require(FileManager.default.changeCurrentDirectoryPath("\(root)/gone"))
                            Fleet.Application.Sweep.remove("\(root)/gone")
                            var hops = Fleet.Application.Hops()
                            try await hops.run()
                        }
                    }
                    #expect(Swift.String(decoding: try #require(ended).standardErrorContent, as: Swift.UTF8.self).contains("cannot resolve the current directory: "))
                }

                #if os(Linux) && arch(x86_64)
                    static let kit = """
                        public actor Store {
                            var held = 0
                            @inline(never) public func hold(_ value: Swift.Int) { held &+= value }
                        }
                        @inline(never) public func held(by store: Store, _ other: Store) async {
                            await store.hold(1)
                            print(await other.held)
                        }
                        @inline(never) public func begun() { Task.detached { print("begun") } }
                        @inline(never) public func asked(_ value: () -> Swift.Int) -> Swift.Int { value() }
                        @inline(never) public func plain(_ a: Swift.Int) -> Swift.Int { a &+ 1 }

                        """

                    private static func built(_ kit: Swift.String = kit) async throws -> Fleet.Application.Stage {
                        let stage = try Self.stage()
                        let low = "@inline(never) public func low(_ a: Swift.Int) -> Swift.Int { a &+ 1 }\n"
                        for (package, module, text) in [("kit", "Kit", kit), ("low", "Low", low)] {
                            try stage.write(text, to: "\(package)/Sources/\(module)/\(module).swift")
                            let objects = "\(stage.root)/kit/.build/out/Intermediates.noindex/\(package).build/Release/\(module).build"
                            try Fleet.Application.Compose.make(objects)
                            let made = try await Fleet.Application.Sweep.Lint.run([
                                "swiftc", "-O", "-wmo", "-g", "-parse-as-library", "-swift-version", "6", "-module-name", module,
                                "-c", "\(stage.root)/\(package)/Sources/\(module)/\(module).swift", "-o", "\(objects)/\(module).o",
                            ])
                            #expect(made.code == 0, "\(made.err)")
                        }
                        return stage
                    }

                    private static func numbers(_ line: Swift.Substring) -> [Swift.Int] {
                        line.split { !$0.isNumber }.compactMap { Swift.Int($0) }
                    }

                    @Test(.hang)
                    func `a function that waits for an actor can change executor, one that starts a task or calls a closure is told apart`() async throws {
                        let stage = try await Self.built()
                        let short = try await Self.run(stage).out
                        #expect(short.split(separator: "\n").count == 1)
                        let numbers = Self.numbers(short[...])
                        try #require(numbers.count == 5)
                        let (switches, functions, spawns, unknown, neither) = (numbers[0], numbers[1], numbers[2], numbers[3], numbers[4])
                        #expect(switches >= 1 && spawns >= 1 && unknown >= 1 && neither >= 1)
                        #expect(switches + spawns + unknown + neither == functions)
                        #expect(short == "kit: \(switches) of \(functions) Swift functions can change executor; \(spawns) start a task; \(unknown) unknown; \(neither) with neither\n")

                        let lines = try await Self.run(stage, "--lines").out.split(separator: "\n").dropFirst()
                        let names = lines.filter { !$0.hasPrefix("    ") }
                        #expect(names.count == switches)
                        #expect(names == names.sorted())
                        #expect(lines.contains { $0.hasPrefix("    ") && $0.hasSuffix("Kit.swift:6") })
                        #expect(lines.contains { $0.hasPrefix("    ") && $0.hasSuffix("Kit.swift:7") })

                        let all = try await Self.run(stage, "--all").out.split(separator: "\n")
                        #expect(all.map { "\($0)\n" }.first == short)
                        #expect(all.dropFirst() == ["low: 0 of 1 Swift functions can change executor; 0 start a task; 0 unknown; 1 with neither"])

                        let json = try await Self.run(stage, "--json", "--lines").out
                        #expect(json == #"{"package":"kit","functions":\#(functions),"switches":\#(switches),"spawns":\#(spawns),"unknown":\#(unknown),"neither":\#(neither)}"# + "\n")
                    }

                    @Test(.hang)
                    func `a package without a function has none that can change executor`() async throws {
                        let stage = try await Self.built("public protocol Kit {}\n")
                        #expect(try await Self.run(stage).out == "kit: 0 of 0 Swift functions can change executor; 0 start a task; 0 unknown; 0 with neither\n")
                    }

                    @Test(.hang)
                    func `a build without release objects, and one that is no object file, cannot be read`() async throws {
                        let stage = try Self.stage()
                        #expect(
                            try await Self.run(stage, "--build", "built", exit: 2).err
                                == "rule codes hops: \(Fleet::Fleet.Error.configuration("no release object files under built/out/Intermediates.noindex: run swift build -c release first"))\n"
                        )
                        try stage.write("no object", to: "kit/.build/out/Intermediates.noindex/kit.build/Release/a.o")
                        #expect(try await Self.run(stage, exit: 2).err.contains("cannot read the object files: "))
                    }
                #endif
            }
        }
    #endif
#endif
