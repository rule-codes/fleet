#if Command && os(Linux)
    import Fleet_Reason
    import Source_Identity
    import Source
    import Source_Swift
    import Command
    import JSON
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang)
    struct `Fleet.Application.Allocations+counted Tests` {
        typealias Scene = Fleet.Application.Allocations.Scene

        static func run(
            _ command: Fleet.Application.Allocations.Stated,
            in scene: Scene,
            exits code: Swift.Int32
        ) async throws -> (lines: [Swift.String], said: Swift.String) {
            let ended = await #expect(
                processExitsWith: .exitCode(code),
                observing: [\.standardOutputContent, \.standardErrorContent]
            ) { [scene = scene as Scene, given = command as Fleet.Application.Allocations.Stated] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    var command = given.command
                    command.reasons = "\(scene.root)/none.json"
                    command.repository = "rule-codes/kit"
                    command.state = given.state
                    try await command.run()
                }
            }
            let result = try #require(ended)
            let output = Swift.String(decoding: result.standardOutputContent, as: Swift.UTF8.self)
            return (output.split(separator: "\n").map(Swift.String.init), Swift.String(decoding: result.standardErrorContent, as: Swift.UTF8.self))
        }

        static func counted(size: Swift.Int, _ files: [Swift.String: Swift.String] = [:]) async throws -> Scene {
            let scene = try await Scene(files)
            let tests = try scene.tests()
            let sum = try #require(tests["Kit.sum(_:)"])
            let grown = try #require(try scene.tests(growing: true)["Kit.sum(_:)"])
            try scene.answer([
                "build": "mkdir -p \"$root/kit/.build/allocations/.build/release\"\n: > \"$root/kit/.build/allocations/.build/release/Kit Allocations-test-runner\"",
                "test": [
                    Scene.counted(try #require(tests["Kit.size()"]), size), Scene.counted(sum, 0),
                    Scene.grown(grown, [(1024, 1, 100), (2048, 1, 200)]),
                ].joined(separator: "\n"),
            ])
            try await scene.stand(
                in: "valgrind",
                """
                #!/bin/bash
                [ "$1" = --version ] && { echo valgrind-3.22.0; exit 0; }
                root=$(dirname "$(dirname "$0")")
                echo "$*" >> "$root/executed"
                for word in "$@"; do case $word in --callgrind-out-file=*) out=${word#*=} ;; esac; done
                [ "$(wc -l < "$root/executed")" = 1 ] && { echo 'a test that stops' >> "$(dirname "$out")/tests"; ended=1; }
                printf 'part: 1\\ndesc: Trigger: Client Request: %s\\t1024\\ntotals: 5000\\n' '\(grown)' > "$out"
                printf 'part: 2\\ndesc: Trigger: Client Request: %s\\t2048\\ntotals: 10000\\n' '\(grown)' >> "$out"
                exit ${ended:-0}

                """
            )
            return scene
        }

        @Test
        func `a count prints each call, its growth, what is not counted and the commit, and is red over a missing count`() async throws {
            let scene = try await Self.counted(size: 0)
            defer { scene.remove() }
            try await scene.commit()
            let (lines, _) = try await Self.run(.init(), in: scene, exits: 1)
            #expect(lines.contains("Kit: 2 calls counted (0 by hand), 1 public declarations not counted, 0 not on this platform"))
            #expect(lines.contains("    held\tKit.size()\t0\t0"))
            #expect(lines.contains("    growth: 1 calls counted at n and 2n elements, 1 with their instructions, 0 not measured"))
            #expect(lines.contains { $0.hasPrefix("    not counted: 1 ") })
            let last = try #require(lines.last)
            #expect(last.hasPrefix("red: 2 calls counted, 0 over, 1 public declarations not counted without a recorded reason: 1 to count by hand, 0 the tool failed on; kit at "))
            #expect(last.hasSuffix(" with uncommitted changes"))
            #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/executed")?.contains("--skip /`?a test that stops`?\\(") == true)
        }

        @Test
        func `the options are read by their names`() throws {
            let command = try Command.parse(
                Fleet.Application.Allocations.self,
                from: [
                    "--build", "b", "--lines", "--all", "--check", "--count", "--json", "--path", "p", "--limit", "7", "--inventory", "i", "--baselines", "d", "--keep", "k", "--targets", "A,B",
                    "--parts", "2",
                    "--jobs", "3",
                ],
                initial: .init()
            )
            #expect(command.lines && command.all && command.check && command.count && command.json)
            #expect([command.build, command.path, command.limit.argument, command.inventory, command.baselines] == ["b", "p", "7", "i", "d"])
            #expect(command.targets == "A,B" && command.parts == 2 && command.jobs == 3 && command.keep == "k")
        }

        @Test
        func `the line of a refused call has the compiler's message`() {
            let line = Fleet.Application.Allocations.line(target: "Kit", declaration: "Kit.size()", reason: Source::Source.Swift.Plan.Refusal.refused, message: "no such call")
            #expect(line.hasSuffix(#","cause":"tool failed","message":"no such call"}"#))
        }

        @Test
        func `the kept counts of an original are those of the same hand-written files, by name and text`() async throws {
            let scene = try await Scene(["Tests/Allocations/Kit/A.swift": "// a\n"])
            defer { scene.remove() }
            func key() async throws -> Swift.String {
                let command = Fleet.Application.Allocations(count: true, path: scene.checkout)
                let (source, countings) = try command.gathered()
                return try await command.key(countings, source: source)
            }
            let first = try await key()
            #expect(first.count == 16)
            #expect(try await key() == first)
            try scene.write(["Tests/Allocations/Kit/A.swift": "// b\n"])
            let changed = try await key()
            Fleet.Application.Sweep.remove("\(scene.checkout)/Tests/Allocations/Kit/A.swift")
            try scene.write(["Tests/Allocations/Kit/B.swift": "// b\n"])
            let renamed = try await key()
            try scene.write(["Tests/Allocations/Values.swift": "enum Values {}\n"])
            let stated = try await key()
            #expect(Swift.Set([first, changed, renamed, stated]).count == 4)
        }

        @Test
        func `a commit is given without a word on changes where git cannot tell them`() async throws {
            let scene = try await Self.counted(size: 0)
            defer { scene.remove() }
            try await scene.commit()
            try await scene.stand(in: "git", "#!/bin/bash\ncase \" $* \" in *\" status \"*) exit 1 ;; esac\nPATH=${PATH#*:} exec git \"$@\"\n")
            let last = try #require(try await Self.run(.init(json: true), in: scene, exits: 1).lines.last)
            #expect(last.contains(#""commit":""#) && !last.contains("uncommitted"))
        }

        @Test
        func `a count in JSON gives each fact on a line, with the recorded reason and the one that no longer counts`() async throws {
            let scene = try await Self.counted(size: 1)
            defer { scene.remove() }
            let counting = try #require(try Fleet.Application.Allocations(count: true, path: scene.checkout).gathered().countings.first)
            let place = try #require(counting.places["Kit.swap(_:)"])
            func reason(_ digest: Swift.String) -> Swift.String {
                #"{"place": "\#(place.name)", "digest": "\#(digest)", "claim": "uncounted", "reason": "it needs a device", "writer": 1}"#
            }
            try scene.write(["Tests/Fixtures/Reasons.json": "[\(reason("\(place.digest)")), \(reason("0000000000000000"))]\n"])
            let (lines, said) = try await Self.run(.init(json: true), in: scene, exits: 1)
            #expect(lines.contains(#"{"target":"Kit","call":"Kit.size()","count":1,"expected":0,"verdict":"over","written":"generated"}"#))
            #expect(
                lines.contains(#"{"target":"Kit","growth":"Kit.sum(_:)","size":1024,"small":1,"large":1,"small bytes":100,"large bytes":200,"small instructions":5000,"large instructions":10000}"#)
            )
            let swap = try #require(lines.first { $0.contains(#""declaration":"Kit.swap(_:)""#) })
            #expect(
                swap.contains(
                    #""recorded":"it needs a device","state":"place","check":"uncounted","place":"\#(place.name)","digest":"\#(place.digest)","list":"reasoned","code":"public static func swap"#
                ),
                "\(swap)"
            )
            #expect(lines.contains { $0.hasPrefix(#"{"state":"reason that does not count","place":"\#(place.name)","digest":"0000000000000000","cause":"its code changed or is gone""#) }, "\(lines)")
            #expect(
                lines.last
                    == #"{"package":"kit","state":"red","counted":2,"over":1,"not counted":0,"to count":0,"failed":0,"recorded":1,"absent":0,"places":1,"places per list":{"reasoned":1},"reasons that count":1,"reasons that do not count":1}"#
            )
            #expect(said.contains("reason that does not count\t\(place.name)\t0000000000000000\t"))
            #expect(try await Self.run(.init(state: true), in: scene, exits: 0).lines.isEmpty)
            try scene.write(["Tests/Fixtures/Reasons.json": "[]"])
            let bare = try await Self.run(.init(state: true), in: scene, exits: 0).lines
            #expect(bare == [#"{"report":"uncounted","repository":"rule-codes/kit","path":"\#(place.name)","digest":"\#(place.digest)","verdict":"stands"}"#])
        }

        @Test
        func `a reason ends when the code it speaks of changes, and its declaration's line says no reason counts`() async throws {
            let scene = try await Self.counted(size: 0)
            defer { scene.remove() }
            let counting = try #require(try Fleet.Application.Allocations(count: true, path: scene.checkout).gathered().countings.first)
            let place = try #require(counting.places["Kit.swap(_:)"])
            try scene.write([
                "Tests/Fixtures/Reasons.json": #"[{"place": "\#(place.name)", "digest": "\#(place.digest)", "claim": "uncounted", "reason": "it needs a device", "writer": 1}]"#,
                "Sources/Kit/Kit.swift": Scene.source.replacing("swap(_ value: Kernel.Handle) {}", with: "swap(_ value: Kernel.Handle) { _ = value }"),
            ])
            let lines = try await Self.run(.init(json: true), in: scene, exits: 1).lines
            let swap = try #require(lines.first { $0.contains(#""declaration":"Kit.swap(_:)""#) })
            #expect(swap.contains(#""list":"unreasoned""#) && !swap.contains("recorded") && !swap.contains("\(place.digest)"), "\(swap)")
            #expect(lines.contains { $0.contains(#""digest":"\#(place.digest)","cause":"its code changed or is gone""#) }, "\(lines)")
            #expect(lines.last?.hasSuffix(#""places":1,"places per list":{"unreasoned":1},"reasons that count":0,"reasons that do not count":1}"#) == true, "\(lines)")
        }

        @Test
        func `a count is green when each public call is counted and holds`() async throws {
            let source = "public enum Kit {\n    public static func size() -> Int { 0 }\n    public static func sum(_ values: [Int]) -> Int { 0 }\n}\n"
            let scene = try await Self.counted(size: 0, ["Sources/Kit/Kit.swift": source])
            defer { scene.remove() }
            let (lines, _) = try await Self.run(.init(), in: scene, exits: 0)
            #expect(lines.last == "green: 2 calls counted in a release build, every count held, 0 public declarations are not on this platform")
            #expect(!lines.contains { $0.hasPrefix("    not counted") })
        }

        @Test
        func `each count is the least that the run and its repeats gave`() async throws {
            let scene = try await Scene([
                "Tests/Allocations/Kit/Kit.size.swift": "extension Allocations { @Test func size() { Self.record(\"Kit.size()\", expected: 0) {} } }\n"
            ])
            defer { scene.remove() }
            let sum = try #require(try scene.tests()["Kit.sum(_:)"])
            let growing = try #require(try scene.tests(growing: true)["Kit.sum(_:)"])
            func run(_ size: Swift.Int, _ expected: Swift.Int, _ count: Swift.Int, bytes: Swift.Int) -> Swift.String {
                [
                    Scene.counted("Kit.size()", size, expected: expected), Scene.counted(sum, count), Scene.counted("Kit.lost()", 1), Scene.grown(growing, [(1024, 1, bytes), (2048, 1, bytes)]),
                ].joined(separator: "\n")
            }
            let first = run(3, 4, 0, bytes: 100).replacing(Scene.counted("Kit.lost()", 1) + "\n", with: "")
            try scene.answer(["test-1": first, "test-2": run(1, 2, 5, bytes: 50), "test-3": run(2, 3, 5, bytes: 70), "test-4": "exit 1"])
            try await scene.stand(in: "valgrind", "#!/bin/bash\nexit 1\n")
            let lines = try await Self.run(.init(json: true, repeats: 2), in: scene, exits: 1).lines
            #expect(lines.contains { $0.contains(#""call":"Kit.size()","count":1,"expected":2,"#) }, "\(lines)")
            #expect(lines.contains { $0.contains(#""call":"Kit.sum(_:)","count":0,"#) })
            #expect(lines.contains { $0.contains(#""small bytes":50,"large bytes":50"#) })
            #expect(!lines.contains { $0.contains("Kit.lost()") })
            #expect(scene.calls.count { $0.hasPrefix("test ") } == 3)
        }

        @Test
        func `a declaration of another platform is absent, and a growth the compiler refused is named`() async throws {
            let source =
                "public enum Kit {\n    public static func sum(_ values: [Int]) -> Int { 0 }\n    public static func flags(_ values: Set<Bool>) -> Int { 0 }\n    #if os(Windows)\n    public static func only() -> Int { 0 }\n    #endif\n}\n"
            let scene = try await Scene(["Sources/Kit/Kit.swift": source])
            defer { scene.remove() }
            let growing = try #require(try scene.tests(growing: true)["Kit.sum(_:)"])
            let tests = try scene.tests()
            try scene.answer([
                "build-1": Scene.refused(at: "Self.grown(\"\(growing)\"", "too large") + "\nexit 1",
                "test": Scene.counted(try #require(tests["Kit.sum(_:)"]), 0) + "\n" + Scene.counted(try #require(tests["Kit.flags(_:)"]), 0) + "\n" + Scene.printed(["platform", "0", "false", "Kit"]),
            ])
            let (lines, _) = try await Self.run(.init(json: true), in: scene, exits: 0)
            #expect(lines.contains { $0.hasPrefix(#"{"target":"Kit","unmeasured":"Kit.sum(_:)","reason":"the compiler refused its call with a collection"#) })
            #expect(
                lines.last
                    == #"{"package":"kit","state":"green","counted":2,"over":0,"not counted":0,"to count":0,"failed":0,"recorded":0,"absent":1,"places":0,"places per list":{},"reasons that count":0,"reasons that do not count":0}"#
            )
            #expect(lines.contains { $0.hasPrefix(#"{"target":"Kit","unmeasured":"Kit.flags(_:)","reason":"its "#) && $0.contains("no way to make 1024 distinct elements") }, "\(lines)")
        }

        @Test
        func `a package without a public call is empty, and nothing is built`() async throws {
            let scene = try await Scene(["Sources/Kit/Kit.swift": "enum Kit {}\n"])
            defer { scene.remove() }
            #expect(try await Self.run(.init(), in: scene, exits: 0).lines == ["empty: kit has no public call"])
            let json = #"{"package":"kit","state":"empty","counted":0,"over":0,"not counted":0,"to count":0,"failed":0,"places":0,"places per list":{}}"#
            #expect(try await Self.run(.init(json: true), in: scene, exits: 0).lines == [json])
            #expect(scene.calls.isEmpty)
        }

        @Test
        func `a count that could not run says why on standard error, and ends by what went wrong`() async throws {
            for (scripts, code, state, reason) in [
                (["build": "echo 'error: no such module'; exit 1"], 2, "notrun: the scratch package does not build or run", "error: no such module\n"),
                (
                    ["build": "echo '/s/checkouts/json/A.swift:1:2: error: bad'; exit 1"], 1, "notbuilt: kit depends on json, which does not compile",
                    "it depends on json, which does not compile\n/s/checkouts/json/A.swift:1:2: error: bad\n"
                ),
                (["test": Scene.started("lost") + "\nexit 1"], 1, "red: the hand-written counted call \"lost\" stopped the run", "the hand-written counted call \"lost\" stopped the run\n"),
            ] as [([Swift.String: Swift.String], Swift.Int32, Swift.String, Swift.String)] {
                let scene = try await Scene()
                defer { scene.remove() }
                try scene.answer(scripts)
                let (lines, said) = try await Self.run(.init(), in: scene, exits: code)
                #expect(lines.last?.hasPrefix(state) == true, "\(lines)")
                #expect(said.contains(reason), "\(said)")
            }
        }

        @Test
        func `a checkout or a manifest that cannot be counted is refused by name`() async throws {
            let scene = try await Scene(["Package.swift": "let package = 1\n"])
            defer { scene.remove() }
            #expect(try await Self.run(.init(path: "absent"), in: scene, exits: 2).said.contains("cannot resolve --path absent: "))
            #expect(try await Self.run(.init(path: "Package.swift"), in: scene, exits: 2).said.contains("--path Package.swift is not a folder"))
            #expect(try await Self.run(.init(path: ""), in: scene, exits: 2).said.contains("Package.swift names no package"))
        }

        @Test
        func `a limit is a whole number of seconds that a run can wait for, and any other is refused`() throws {
            typealias Allocations = Fleet.Application.Allocations
            #expect(try Command.parse(Allocations.self, from: ["--limit", "65535"], initial: .init()).limit.quiet == 131_340)
            for text in ["0", "-1", "65536", "9223372036854775807", "9223372036854775808", "ten"] {
                #expect(throws: (any Swift.Error).self) { try Command.parse(Allocations.self, from: ["--limit", text], initial: .init()) }
            }
            #expect(Allocations().limit.seconds == Benchmark.Suite.limit)
            #expect(Allocations().limit.quiet == Swift.Int(Benchmark.Suite.patience(Benchmark.Suite.limit).components.seconds) + 240)
            #expect(Swift.Int(Allocations().repeats) + 1 == Benchmark.Suite.runs)
            #expect(Allocations.Limit(argument: "7")?.argument == "7")
        }
    }

    extension Fleet.Application.Allocations {
        struct Stated: Swift.Codable, Swift.Sendable {
            var count = true
            var check = false
            var lines = false
            var all = false
            var json = false
            var path = "."
            var inventory = ""
            var baselines = ""
            var keep = ""
            var targets = ""
            var parts: Swift.UInt16 = 0
            var jobs: Swift.UInt16 = 0
            var repeats: Swift.UInt8 = 0
            var state = false
        }
    }

    extension Fleet.Application.Allocations.Stated {
        var command: Fleet.Application.Allocations {
            .init(
                lines: lines,
                all: all,
                check: check,
                count: count,
                json: json,
                path: path,
                inventory: inventory,
                baselines: baselines,
                keep: keep,
                targets: targets,
                parts: parts,
                jobs: jobs,
                repeats: repeats
            )
        }
    }

    extension `Fleet.Application.Allocations+counted Tests` {
        static func original(of scene: Scene, stating commit: (Swift.String) -> Swift.String) async throws -> Swift.String {
            let upstream = "\(scene.root)/original"
            for step in [
                ["git", "clone", "--quiet", scene.checkout, upstream], ["git", "-C", scene.checkout, "remote", "add", "origin", "https://github.com/rule-forks/kit"],
            ] {
                let run = try await Fleet.Application.Sweep.Lint.run(step)
                #expect(run.code == 0, "\(step): \(run.err)")
            }
            let head = try await Fleet.Application.Sweep.Lint.run(["git", "-C", upstream, "rev-parse", "HEAD"]).out.filter { !$0.isWhitespace }
            let inventory = "\(scene.root)/inventory.json"
            let row = #"{"repository": "rule-forks/kit", "class": "fork", "upstream": "\#(upstream)"\#(commit(head))}"#
            try Fleet.Application.Compose.write(#"{"placement": [\#(row)]}"#, at: inventory)
            return head
        }

        @Test
        func `a fork is held to the count of its original, which is kept for the next run`() async throws {
            let scene = try await Self.counted(size: 3)
            defer { scene.remove() }
            try await scene.commit()
            let head = try await Self.original(of: scene) { #", "baseline": "\#($0)""# }
            let inventory = "\(scene.root)/inventory.json"
            let (lines, said) = try await Self.run(.init(inventory: inventory), in: scene, exits: 1)
            #expect(lines.contains("    held\tKit.size()\t3\t3\toriginal 3"), "\(lines) \(said)")
            let compared = "; a fork: 2 calls compared with the original at \(head.prefix(12)), 0 it lacks and 0 not counted in it held to zero rule"
            #expect(lines.last?.hasSuffix(compared) == true)
            let builds = scene.calls.count { $0.hasPrefix("build ") }
            #expect(builds == 2)
            let again = try await Self.run(.init(json: true, inventory: inventory), in: scene, exits: 1).lines
            #expect(again.contains { $0.contains(#""count":3,"expected":3,"verdict":"held","written":"generated","original":3"#) })
            #expect(again.last?.contains(#""compared":"a fork: 2 calls compared"#) == true)
            #expect(scene.calls.count { $0.hasPrefix("build ") } == builds + 1)
        }

        static func computed(in scene: Scene) async throws {
            let upstream = "\(scene.root)/original"
            _ = try await Self.original(of: scene) { #", "baseline": "\#($0)""# }
            try Fleet.Application.Compose.write("let package = Package(name: \"kit\", products: products, targets: targets)\n", at: "\(upstream)/Package.swift")
            let commit = try await Fleet.Application.Sweep.Lint.run([
                "git", "-C", upstream, "-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "--quiet", "--all", "--message=computed",
            ])
            #expect(commit.code == 0, "\(commit.err)")
            let head = try await Fleet.Application.Sweep.Lint.run(["git", "-C", upstream, "rev-parse", "HEAD"]).out.filter { !$0.isWhitespace }
            let row = #"{"repository": "rule-forks/kit", "class": "fork", "upstream": "\#(upstream)", "baseline": "\#(head)"}"#
            try Fleet.Application.Compose.write(#"{"placement": [\#(row)]}"#, at: "\(scene.root)/inventory.json")
        }

        @Test
        func `an original that computes its products is read as SwiftPM evaluates it, and counted`() async throws {
            let scene = try await Self.counted(size: 3)
            defer { scene.remove() }
            try await scene.commit()
            try await Self.computed(in: scene)
            let products = #""products": [{"name": "Kit", "targets": ["Kit"], "type": {"library": ["automatic"]}}]"#
            try scene.answer(["dump-package": #"echo '{"name": "kit", \#(products), "targets": [{"name": "Kit", "type": "regular"}]}'"#])
            let (lines, said) = try await Self.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1)
            #expect(lines.contains("    held\tKit.size()\t3\t3\toriginal 3"), "\(lines) \(said)")
        }

        @Test
        func `an original whose manifest SwiftPM cannot evaluate is named so, not taken for one without the calls`() async throws {
            let scene = try await Self.counted(size: 3)
            defer { scene.remove() }
            try await scene.commit()
            try await Self.computed(in: scene)
            try scene.answer(["dump-package": "echo 'error: no such tools version' >&2; exit 1"])
            let (lines, said) = try await Self.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1)
            #expect(said.contains("SwiftPM cannot read its manifest: ") && said.contains("no such tools version"), "\(lines) \(said)")
        }

        @Test
        func `a call that is over is counted again on both sides, alone in its process, and judged by the middle count`() async throws {
            let scene = try await Self.counted(size: 0)
            defer { scene.remove() }
            try await scene.commit()
            _ = try await Self.original(of: scene) { #", "baseline": "\#($0)""# }
            let size = try #require(try scene.tests()["Kit.size()"])
            try scene.answer([
                "test": """
                case "$PWD $*" in
                    *comparisons*--filter*) if [ $((number % 5)) = 0 ]; then \(Scene.counted(size, 84)); else \(Scene.counted(size, 91)); fi ;;
                    *comparisons*) \(Scene.counted(size, 84)) ;;
                    *) \(Scene.counted(size, 89)) ;;
                esac
                """
            ])
            let stated = Fleet.Application.Allocations.Stated(inventory: "\(scene.root)/inventory.json", baselines: "\(scene.root)/kept")
            let first = try await Self.run(stated, in: scene, exits: 1).lines
            #expect(first.contains("    held\tKit.size()\t89\t91\toriginal 91"), "\(first)")
            #expect(scene.calls.count { $0.contains("--filter") } == 10)
            let again = try await Self.run(stated, in: scene, exits: 1).lines
            #expect(again.contains("    held\tKit.size()\t89\t91\toriginal 91"), "\(again)")
            #expect(scene.calls.count { $0.contains("--filter") } == 15)
        }

        @Test
        func `a call that is over is counted apart by the test program itself, where the build made one`() async throws {
            let scene = try await Self.counted(size: 0)
            defer { scene.remove() }
            try await scene.commit()
            _ = try await Self.original(of: scene) { #", "baseline": "\#($0)""# }
            let size = try #require(try scene.tests()["Kit.size()"])
            try await scene.stand(
                in: "runner",
                "#!/bin/bash\necho \"$*\" >> \"$PWD/alone\"\ncase \"$PWD\" in *comparisons) \(Scene.counted(size, 91)) ;; *) \(Scene.counted(size, 89)) ;; esac\n"
            )
            try await scene.stand(in: "valgrind", "#!/bin/bash\nexit 1\n")
            try scene.answer([
                "build": """
                case "$*" in *comparisons*) made=comparisons ;; *) made=allocations ;; esac
                mkdir -p "$root/kit/.build/$made/.build/release" && cp "$root/bin/runner" "$root/kit/.build/$made/.build/release/Kit Allocations-test-runner"
                """,
                "test": "case \"$PWD\" in *comparisons) \(Scene.counted(size, 84)) ;; *) \(Scene.counted(size, 89)) ;; esac",
            ])
            let (lines, said) = try await Self.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1)
            #expect(lines.contains("    held\tKit.size()\t89\t91\toriginal 91"), "\(lines) \(said)")
            #expect(!scene.calls.contains { $0.contains("--filter") })
            for made in ["allocations", "comparisons"] {
                let alone = Fleet.CI.Command.text(atPath: "\(scene.checkout)/.build/\(made)/alone")?.split(separator: "\n") ?? []
                #expect(alone.count == 5 && alone.allSatisfy { $0.hasPrefix("--testing-library swift-testing --no-parallel --filter ") }, "\(alone)")
            }
        }

        @Test
        func `what a fork has beyond its original, or its original does not count, is held to zero and named`() async throws {
            let files = [
                "Sources/Kit/Kit.swift":
                    "public enum Kit {\n    public static func size() -> Int { 0 }\n    public static func old() -> Int { 0 }\n    #if os(Windows)\n    public static func only() -> Int { 0 }\n    #endif\n}\n",
                "Tests/Allocations/Values.swift": "enum Values { static let one: Int = 1 }\n",
                "Tests/Allocations/Kit/Kit.size.swift": "extension Allocations { @Test func size() { Self.record(\"Kit.size()\", expected: 0) {} } }\n",
            ]
            let scene = try await Scene(files)
            defer { scene.remove() }
            try await scene.commit()
            _ = try await Self.original(of: scene) { #", "baseline": "\#($0)""# }
            try scene.write(["Sources/Kit/Kit.swift": files["Sources/Kit/Kit.swift", default: ""].replacing("old()", with: "new()")])
            try scene.answer([
                "test": Scene.counted("Kit.size()", 2) + "\n" + Scene.printed(["platform", "0", "false", "Kit"])
                    + "\n" + Scene.counted(try #require(try scene.tests()["Kit.new()"]), 1)
            ])
            let stated = Fleet.Application.Allocations.Stated(json: true, inventory: "\(scene.root)/inventory.json", baselines: "\(scene.root)/kept")
            let lines = try await Self.run(stated, in: scene, exits: 1).lines
            #expect(lines.contains { $0.contains(#""call":"Kit.size()","count":2,"expected":2,"verdict":"held","written":"by hand","original":2"#) }, "\(lines)")
            #expect(lines.contains { $0.contains(#""call":"Kit.new()","count":1,"expected":0,"verdict":"over","written":"generated","comparison":"the original has no such call""#) })
            let kept = try Fleet.Application.Sweep.Graph.entries(of: "\(scene.root)/kept")
            #expect(kept.count == 1 && kept.allSatisfy { $0.hasPrefix("original-") && $0.hasSuffix(".json") })
            #expect(try #require(kept.first.flatMap { Fleet.CI.Command.text(atPath: "\(scene.root)/kept/\($0)") }).contains("not on this platform"))
        }

        @Test
        func `a repository of rule-forks asks rule.codes for its original, and one that is no fork has none`() async throws {
            let scene = try await Self.counted(size: 0)
            defer { scene.remove() }
            try await scene.commit(origin: "https://github.com/rule-forks/kit")
            try await scene.stand(in: "curl", "#!/bin/bash\necho 'curl: (22) The requested URL returned error: 404' >&2\nexit 22\n")
            let (lines, said) = try await Self.run(.init(), in: scene, exits: 1)
            #expect(said.contains("rule codes allocations: rule.codes' inventory cannot be read: "))
            #expect(lines.last?.contains("; a fork: 0 calls compared with the original, ") == true)

            try Fleet.Application.Compose.write(#"{"placement": [{"repository": "rule-forks/kit", "class": "atom"}]}"#, at: "\(scene.root)/inventory.json")
            #expect(try await Self.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1).lines.last?.contains("a fork:") == false)
        }

        @Test
        func `without a path the pushed head is counted, at the commit the scratch package pinned`() async throws {
            let scene = try await Scene(["Tests/Allocations/Kit/Kit.size.swift": "extension Allocations { @Test func size() { Self.record(\"Kit.size()\", expected: 0) {} } }\n"])
            defer { scene.remove() }
            let pins = #"{"pins": [{"identity": "kit", "state": {"revision": "a1b2"}}], "version": 3}"#
            try scene.answer(["build-2": "echo '\(pins)' > \"$root/kit/.build/allocations/Package.resolved\"", "test": Scene.counted("Kit.size()", 0)])
            let first = try await Self.run(.init(path: ""), in: scene, exits: 1)
            #expect(first.lines.last?.hasSuffix("; kit at a1b2") == false)
            #expect(Fleet.CI.Command.text(atPath: "\(scene.checkout)/.build/allocations/Tests/Kit Allocations/Written/Written Kit.size.swift") != nil)
            #expect(!scene.calls.contains { $0.contains(" edit ") })
            #expect(try await Self.run(.init(path: ""), in: scene, exits: 1).lines.last?.hasSuffix("; kit at a1b2") == true)
        }

        @Test
        func `a hand-written call that prints no count is named on standard error`() async throws {
            let scene = try await Scene(["Tests/Allocations/Kit/Kit.size.swift": "extension Allocations { @Test func size() { Self.record(\"Kit.size()\", expected: 0) {} } }\n"])
            defer { scene.remove() }
            let growing = try #require(try scene.tests(growing: true)["Kit.sum(_:)"])
            try scene.answer(["test": Scene.grown(growing, [(1024, 1, 1), (2048, 1, 1)])])
            try await scene.stand(in: "valgrind", "#!/bin/bash\nexit 0\n")
            let (lines, said) = try await Self.run(.init(), in: scene, exits: 1)
            #expect(said.contains("the hand-written counted call for Kit.size() printed no count\n"))
            #expect(lines.contains("    growth: 1 calls counted at n and 2n elements, 0 with their instructions, 0 not measured"))
        }

        @Test
        func `a fork whose original is not stated or does not build is held to zero, and says so`() async throws {
            let scene = try await Self.counted(size: 3)
            defer { scene.remove() }
            try await scene.commit()
            let inventory = "\(scene.root)/inventory.json"
            _ = try await Self.original(of: scene) { _ in "" }
            let unstated = try await Self.run(.init(inventory: inventory), in: scene, exits: 1)
            #expect(unstated.lines.contains { $0.hasPrefix("    over\tKit.size()\t3\t0\tnot counted in the original: rule.codes' inventory states no upstream and baseline of rule-forks/kit") })

            let missing = try await Self.run(.init(inventory: "\(scene.root)/absent.json"), in: scene, exits: 1)
            #expect(missing.said.contains("rule codes allocations: rule.codes' inventory cannot be read: "))
        }

        @Test
        func `an original that does not build is named with the compiler's error`() async throws {
            let scene = try await Self.counted(size: 3)
            defer { scene.remove() }
            try await scene.commit()
            let head = try await Self.original(of: scene) { #", "baseline": "\#($0)""# }
            try scene.answer(["build-2": "echo 'error: the original is old'; exit 1"])
            let (lines, said) = try await Self.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1)
            #expect(said.contains("rule codes allocations: the original at \(head) does not build or run here: error: the original is old\n"))
            try scene.answer(["build-2": "exit 0", "update": "exit 1", "update-3": "exit 0"])
            let silent = try await Self.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1).said
            #expect(silent.contains("rule codes allocations: the original at \(head) does not build or run here\n"), "\(silent)")
            #expect(lines.last?.contains("0 calls compared with the original at \(head.prefix(12)), 0 it lacks and 2 not counted in it held to zero rule: the original at") == true)
        }
    }

    extension `Fleet.Application.Allocations+counted Tests` {
        static let suite = "#if !DEBUG\n@Suite struct Performance { let count = Allocation.Count.measure }\n#endif\n"

        @Test
        func `the check of the counted suites passes only when a counted test ran and held`() async throws {
            for (files, scripts, code, line) in [
                ([:], [:], 1, "fail: no counted suite (a test file guarded by `!DEBUG` that calls `Allocation.Count.measure`)"),
                (["Tests/Kit Tests/A.swift": Self.suite], ["build": "echo 'error: broken' >&2; exit 1"], 1, "fail: the release test build fails"),
                (["Tests/Kit Tests/A.swift": Self.suite], ["test": "exit 1"], 1, "fail: a counted test failed in the release build"),
                (["Tests/Kit Tests/A.swift": Self.suite], [:], 1, "fail: no counted test ran in the release build"),
                (
                    ["Tests/Kit Tests/A.swift": Self.suite], ["test": Scene.printed(["Test \"a\" passed after 0.1 seconds."])], 0,
                    "pass: 1 counted tests ran in a release build and held"
                ),
            ] as [([Swift.String: Swift.String], [Swift.String: Swift.String], Swift.Int32, Swift.String)] {
                let scene = try await Scene(files)
                defer { scene.remove() }
                try scene.answer(scripts)
                let (lines, said) = try await Self.run(.init(count: false, check: true), in: scene, exits: code)
                #expect(lines == [line])
                #expect(said.contains("error: broken") == (line == "fail: the release test build fails"), "\(said)")
            }
        }
    }
#endif
