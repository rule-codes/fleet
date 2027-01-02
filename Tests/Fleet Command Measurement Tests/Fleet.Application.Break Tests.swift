#if Command
    import Cardinal
    import Tagged
    import Text
    import Test_Coverage
    import Test_Apple_Stream
    #if os(Linux)
        import Test
        import Test_Mutation
        import Source
        import Source_Identity
        import Git
        import Fleet
        import Fleet_Limits
        import Fleet_Reason
        import Process
        import Standard_Library_Extensions_Test_Support
        import Testing

        @testable import Fleet_Command

        @Suite struct `Fleet.Application.Break Tests` {
            static let manifest = """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(
                    name: "shapes",
                    products: [.library(name: "Shapes", targets: ["Shapes", "CShapes"])],
                    targets: [.target(name: "Shapes", dependencies: ["CShapes"]), .target(name: "CShapes"), .testTarget(name: "Shapes Tests", dependencies: ["Shapes"])]
                )
                """

            static let source = """
                public enum Side { case left(Int), right(Int) }
                extension Side {
                    public static func same(_ first: Self, _ second: Self) -> Bool {
                        switch (first, second) {
                        case (.left(let first), .left(let second)): return first == second
                        case (.right(let first), .right(let second)): return first == second
                        default: return false
                        }
                    }
                    public static func isLong(_ length: Int) -> Bool {
                        guard length > 10 else { return false }; return true
                    }
                    public static func doubled(_ value: Int) -> Int {
                        let doubled = value * 2
                        precondition(value >= 0, "a length is zero or more, not \\(value)")
                        return doubled
                    }
                    public static func least(_ value: Int) -> Int {
                        precondition(value != 7, "never tested")
                        return value
                    }
                    public static func refused(_ value: Int) -> Int {
                        if value > 3 {
                            let more = value + 1
                            preconditionFailure("\\(more) is too much")
                        }
                        return value
                    }
                    static func stop(_ value: Int) -> Never { preconditionFailure("too much") }
                    public static func small(_ value: Int) -> Int {
                        if value < 100 { return value }
                        stop(value)
                    }
                    public static func picked(_ value: Int?) -> Int {
                        value ?? 7
                    }
                    public init(_ value: Int) {
                        if value < 0 { self = .left(value); return }
                        self = .right(value)
                    }
                    public static func halved(_ value: Int) -> Int { value / 2 }
                    public static func isWide(_ width: Int) -> Bool { guard width > 20 else { return false }; return true }
                }
                """

            static let tests = """
                import Foundation
                import Shapes
                import Testing
                @Suite struct `Side Tests` {
                    @Test func same() {
                        #expect(Side.same(.left(1), .left(1)) && !Side.same(.left(1), .left(2)))
                        #expect(Side.same(.right(1), .right(1)) && !Side.same(.right(1), .right(2)))
                    }
                    @Test func isLong() { #expect(Side.isLong(20) && !Side.isLong(5)) }
                    @Test func isWide() { #expect(Side.isWide(30) && !Side.isWide(5)) }
                    @Test func doubled() async {
                        #expect(Side.doubled(0) == 0 && Side.doubled(4) == 8)
                        await #expect(processExitsWith: .failure) { _ = Side.doubled(-1) }
                    }
                    @Test func refused() async {
                        #expect(Side.refused(3) == 3)
                        await #expect(processExitsWith: .failure) { _ = Side.refused(4) }
                    }
                    @Test func small() async {
                        #expect(Side.small(99) == 99)
                        await #expect(processExitsWith: .failure) { _ = Side.small(100) }
                    }
                    @Test func picked() { #expect(Side.picked(3) == 3) }
                    @Test func start() { #expect(Side.same(.init(-1), .left(-1)) && Side.same(.init(0), .right(0))) }
                    @Test func unsteady() { #expect(ProcessInfo.processInfo.environment["TEST_MUTATION"] == nil || Bool.random()) }
                    #if DEBUG
                        @Test func halved() { #expect(Side.halved(4) == 2) }
                    #endif
                }
                """

            @Test(.hang)
            func `only a real gap is reported: not what the compiler refuses, what only a debug build tests, or what a random failure hides`() async throws {
                let root = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/break tests/shapes"
                Fleet.Application.Sweep.remove(root)
                for directory in ["Sources/Shapes", "Tests/Shapes Tests"] { try Fleet.Application.Compose.make("\(root)/\(directory)") }
                try Fleet.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
                try Fleet.Application.Compose.write(Self.source, at: "\(root)/Sources/Shapes/Side.swift")
                try Fleet.Application.Compose.make("\(root)/Sources/CShapes/include")
                try Fleet.Application.Compose.write("int shapes(void);\n", at: "\(root)/Sources/CShapes/include/shapes.h")
                try Fleet.Application.Compose.write("int shapes(void) { return 1; }\n", at: "\(root)/Sources/CShapes/shapes.c")
                try Fleet.Application.Compose.write(Self.tests, at: "\(root)/Tests/Shapes Tests/Side Tests.swift")

                var trial = try await Fleet.Application.Break.Trial(root: root, build: "\(root)/.build", bodies: false)
                let regions = try await trial.regions()
                #expect(regions.unrun.map(\.start.line).reduce(into: [Text::Text.Line.Number]()) { if $0.last != $1 { $0.append($1) } } == [7, 18, 19, 35])

                let breaks = Test::Test.Mutation.Source(Self.source, file: "Sources/Shapes/Side.swift").mutations
                let place = try #require(breaks.first { $0.change == "`length > 10`: > became >=" }?.identity)
                let agreed = try #require(breaks.first { $0.change == "`width > 20`: > became >=" }?.identity)
                let writer = try #require(Fleet::Fleet.Reason.Job(1))
                let stretch = try #require(trial.unrun(regions).found.first { $0.region.start.line == 35 })
                #expect(stretch.text == "7")
                trial.reasons = [
                    .init(place: .init(name: place.name, digest: "0000000000000000"), claim: .unnoticeable, text: "of older code", writer: writer),
                    .init(place: agreed, claim: .unnoticeable, text: "20 never comes", writer: writer),
                    .init(place: stretch.identity, claim: .unreachable, text: "every caller has a value", writer: writer),
                ]
                let unrun = trial.unrun(regions)
                #expect(unrun.judged.reason(at: stretch.identity)?.text == "every caller has a value")
                #expect(unrun.found.filter { unrun.judged.reason(at: $0.identity) != nil } == [stretch])
                #expect(unrun.judged.refused.isEmpty)
                let outcome = try await trial.tried(regions.all)
                #expect(outcome.reasoned.map(\.1) == ["20 never comes"])
                #expect(outcome.judged.fault(at: place) == .changed)
                #expect(outcome.judged.refused.count == 1)
                #expect(outcome.unnoticed.map { "\($0.position.line) \($0.change)" } == ["11 `length > 10`: > became >="])
                #expect(outcome.refused.map(\.change) == ["`stop(value)` deleted"])
                #expect(outcome.builds == 2)
                #expect(outcome.noticed == 10)
                #expect(outcome.debug.noticed == 1)
                #expect(outcome.debug.builds == 1)
                #expect(outcome.unsteady.map { "\($0.0.name) \($0.1)" } == ["unsteady() release", "unsteady() debug"])
            }

            @Test(.hang)
            func `the code of a macro target that a test calls is broken, also where the package has no other target`() async throws {
                let root = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/break tests/rules"
                Fleet.Application.Sweep.remove(root)
                for directory in ["Sources/Rules Macro", "Tests/Rules Tests"] { try Fleet.Application.Compose.make("\(root)/\(directory)") }
                let manifest = """
                    // swift-tools-version: 6.2
                    import CompilerPluginSupport
                    import PackageDescription
                    let package = Package(name: "rules", targets: [.macro(name: "Rules Macro"), .testTarget(name: "Rules Tests", dependencies: ["Rules Macro"])])
                    """
                let source = """
                    enum Rules {
                        static func isLong(_ length: Int) -> Bool { length > 10 }
                        static func size() -> Int { 7 }
                    }
                    @main struct Plugin { static func main() {} }
                    """
                let tests = "import Testing\n@testable import Rules_Macro\n@Test func isLong() { #expect(Rules.isLong(20)) }\n"
                try Fleet.Application.Compose.write(manifest, at: "\(root)/Package.swift")
                try Fleet.Application.Compose.write(source, at: "\(root)/Sources/Rules Macro/Rules.swift")
                try Fleet.Application.Compose.write(tests, at: "\(root)/Tests/Rules Tests/Rules Tests.swift")

                let trial = try await Fleet.Application.Break.Trial(root: root, build: "\(root)/.build", bodies: false)
                let regions = try await trial.regions()
                #expect(try trial.unmeasured(regions).isEmpty)
                #expect(regions.unrun.map(\.start.line) == [3, 5])
                let outcome = try await trial.tried(regions.all)
                #expect(outcome.tried == 1)
                #expect(outcome.noticed + outcome.unnoticed.count == 1)
            }

            @Test func `a name of another module does not count as a use, and one in the tests does`() {
                let named = "struct Side { var kind: String { fail() } }\nlet context = Context(debugDescription: \"found \\(kind)\")"
                func changes(_ tests: [Swift.String]) -> [Swift.String] {
                    let trial = Fleet.Application.Break.Trial(
                        root: "/shapes",
                        build: "",
                        bodies: false,
                        manifest: "",
                        sources: ["Sources/Shapes/Side.swift": named, "Sources/Shapes More/Node.swift": "func log(_ node: Node) { print(node.kind) }"],
                        tests: tests,
                        libraries: [("Shapes", "/shapes/Sources/Shapes"), ("Shapes More", "/shapes/Sources/Shapes More")]
                    )
                    return trial.read().flatMap(\.source.mutations).filter { $0.kind != .body }.map(\.change)
                }
                #expect(changes([]) == ["`print(node.kind)` deleted"])
                #expect(changes(["#expect(side.kind == \"side\")"]) == ["`print(node.kind)` deleted", "`fail()` returned \"\""])
            }

            static func isAlive(_ process: Swift.Substring) async throws -> Swift.Bool {
                try await Fleet.Application.Sweep.Lint.run(["bash", "-c", "grep -q '^State:.[^ZX]' /proc/$0/status 2>/dev/null", "\(process)"]).code == 0
            }

            @Test func `a run ends each process it started, one with its own session or without its environment too, and no other`() async throws {
                let started = try await Fleet.Application.Sweep.Lint.run(["bash", "-c", "sleep 3600 > /dev/null 2>&1 & echo $!"])
                let other = try #require(started.out.split(separator: "\n").first)
                defer { _ = try? Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: ["kill", "\(other)"])) }
                let program = "sleep 3600 > /dev/null 2>&1 & echo $!; setsid sleep 3600 > /dev/null 2>&1 & echo $!; env -i sleep 3600 > /dev/null 2>&1 & echo $!; sleep 0.2; exit 3"
                let times = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/break tests/times-of-processes"
                try Fleet.Application.Compose.make("\(try Fleet.Application.Test.Required.here(json: false).root)/.build/break tests")
                let ended = try await Fleet.Application.Break.Timed.run(["bash", "-c", program], times: times, contained: true)
                #expect(ended.code == 3)
                let left = ended.output.split(whereSeparator: \.isWhitespace).filter { Swift.Int($0) != nil }
                #expect(left.count == 3)
                for process in left { #expect(try await !Self.isAlive(process)) }
                #expect(try await Self.isAlive(other))
            }

            @Test(arguments: [
                (script: "printf 'no numbers\\n' >\"$1\"; exit 3", ending: "exit status 3", held: #"the times file held "no numbers\n""#),
                (script: ": >\"$1\"; kill -KILL $$", ending: "ended by signal 9", held: #"the times file held """#),
            ])
            func `a run without processor time says how bash ended and what the times file held`(
                script: Swift.String,
                ending: Swift.String,
                held: Swift.String
            ) async throws {
                let directory = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/timed tests"
                try Fleet.Application.Compose.make(directory)
                do throws(Fleet::Fleet.Error) {
                    _ = try await Fleet.Application.Break.Timed.run(["true"], script: script, times: "\(directory)/times-\(ending)")
                    Issue.record("a run without processor time was measured")
                } catch {
                    let said = "\(error)"
                    #expect(said.contains("bash ended with \(ending); "))
                    #expect(said.contains(held))
                    #expect(!said.contains("\n"))
                }
            }

            #if os(Linux)
                @Test(arguments: [
                    (name: "break", script: Fleet.Application.Break.Timed.script, limits: []),
                    (name: "limits", script: Fleet.Application.Test.Limits.script(shown: false), limits: ["60"]),
                ])
                func `a processor time just below a whole second is read`(name: Swift.String, script: Swift.String, limits: [Swift.String]) async throws {
                    let directory = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/timed-\(name)"
                    try Fleet.Application.Compose.make(directory)
                    let (source, library, times) = ("\(directory)/usage.c", "\(directory)/usage.so", "\(directory)/times")
                    try Fleet.Application.Compose.write(
                        """
                        #include <string.h>
                        #include <sys/resource.h>
                        int getrusage(int who, struct rusage *usage) {
                            static int asked;
                            memset(usage, 0, sizeof *usage);
                            if (who == RUSAGE_CHILDREN && asked++) usage->ru_stime = (struct timeval){11, 999600};
                            return 0;
                        }

                        """,
                        at: source
                    )
                    let compiled = try await Fleet.Application.Sweep.Lint.run(["clang", "-shared", "-fPIC", source, "-o", library])
                    #expect(compiled.code == 0, "\(compiled.err)")
                    let ended = try await Fleet.Application.Sweep.Lint.ended(
                        ["env", "LD_PRELOAD=\(library)", "bash", "-c", script, "bash", times] + limits + ["true"]
                    )
                    #expect(try Fleet.Application.Break.Timed.processor(times: times, of: "true", ended: ended) == .init(milliseconds: 12_000))
                }
            #endif

            static func measured(_ script: Swift.String, named name: Swift.String, longest: Swift.Int = 60) async throws -> Fleet.Application.Break.Trial.Runner {
                let copy = "/tmp/rule-break-\(name)-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(copy) }
                try Fleet.Application.Compose.make(copy)
                let made = try await Fleet.Application.Sweep.Lint.run([
                    "bash", "-c", "printf %s \"$1\" > \"$0\" && chmod +x \"$0\"", "\(copy)/runner", "#!/bin/bash\n\(script)\n",
                ])
                #expect(made.code == 0, "\(made.err)")
                return try await Fleet.Application.Break.Trial.measured(("\(copy)/runner", copy, [], 1, false), in: copy, .debug, longest: longest)
            }

            @Test func `tests that take longer than a trial allows are said to, and slow ones give each round more time`() async throws {
                let message = await #expect(throws: Fleet::Fleet.Error.self) { try await Self.measured("while :; do :; done", named: "endless", longest: 1) }
                let said = try #require(message.map { "\($0)" })
                #expect(said.hasPrefix("UNMEASURED: no break can be tried: with nothing broken, the tests of "))
                #expect(said.hasSuffix("/runner take more than 1 seconds in the debug copy, where they run one after another"))
                let slow = try await Self.measured("i=0; while [ $i -lt 400000 ]; do i=$((i + 1)); done", named: "slow")
                #expect(slow.seconds >= 3)
                #expect(slow.capped)
                #expect(Fleet.Application.Break.Trial.notice(slow, .debug) == nil)
                #expect(Fleet.Application.Break.Trial.notice(("/copy/runner", "", [], Fleet::Fleet.Limits.runaway, true), .debug) == nil)
                let long = Fleet.Application.Break.Trial.notice(("/copy/Slow Tests-test-runner", "", [], 330, true), .release)
                #expect(
                    long
                        == "rule codes break: one run of Slow Tests-test-runner takes about 110 seconds in the release copy; 24 runs with nothing broken and one for each change follow, four at a time"
                )
            }

            @Test func `a run has a fifth of the memory of the machine, unless the tests need more with nothing broken`() async throws {
                #expect(try await Self.measured("[ \"$(ulimit -d)\" != unlimited ]", named: "small").capped)
                #expect(try await !Self.measured("[ \"$(ulimit -d)\" = unlimited ]", named: "large").capped)
                #expect(try await Self.measured("exit 1", named: "failing").capped)
                let share = Fleet.Application.Break.Trial.share
                let given = try await Fleet.Application.Sweep.Lint.run(["bash", "-c", share, "bash", "5", "bash", "-c", "ulimit -d; awk '/^MemTotal:/ { print $2 }' /proc/meminfo"])
                let numbers = given.out.split(whereSeparator: \.isWhitespace).compactMap { Swift.Int($0) }
                #expect(numbers.count == 2 && numbers[0] == numbers[1] / 5)
            }

            @Test func `a push reads one line for each unnoticed change, and their number`() {
                let found = Test::Test.Mutation.Source("func a() {\n    if ready { go() }\n    stop()\n}", file: "Sources/Side.swift").mutations.filter { $0.kind != .body }
                #expect(
                    Fleet.Application.Break.Trial.pushed(found) == [
                        "Sources/Side.swift:2: `ready` negated", "Sources/Side.swift:2: `go()` deleted", "Sources/Side.swift:3: `stop()` deleted",
                        "3 changes on changed lines that no test notices",
                    ]
                )
                #expect(Fleet.Application.Break.Trial.pushed([]) == ["0 changes on changed lines that no test notices"])
            }

            @Test func `a run that a limit ended is stopped, and any other failure has noticed the break`() {
                #expect([0, 69].map(Fleet.Application.Break.Verdict.init(code:)) == [.unnoticed, .unnoticed])
                #expect([124, 137, 152].map(Fleet.Application.Break.Verdict.init(code:)) == [.stopped, .stopped, .stopped])
                #expect([1, 132].map(Fleet.Application.Break.Verdict.init(code:)) == [.noticed, .noticed])
            }
        }
    #endif
#endif
