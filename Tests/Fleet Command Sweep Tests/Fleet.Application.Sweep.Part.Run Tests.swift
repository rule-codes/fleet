#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import File_System
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Part.Run {
        @Suite(.hang) struct Test {
            static func results(
                of script: Swift.String,
                silence: Swift.Int = 900,
                deadline: Swift.Int = 18000,
                least: Swift.Int = 300,
                alpha platforms: Swift.String = ""
            ) async throws -> [Swift.String: Sweep::Sweep.Result] {
                let work = "/tmp/rule-sweep-part-\(Swift.Int.random(in: 0..<1_000_000_000))"
                defer { Fleet.Application.Sweep.remove(work) }
                try Fleet.Application.Compose.make("\(work)/logs")
                try Fleet.Application.Compose.make("\(work)/composed/logs")
                try Fleet.Application.Compose.write(
                    #"{"parts":[{"id":"linux-1","tested":["alpha","beta"],"members":["alpha","beta"],"files":2}]}"#,
                    at: "\(work)/plan.json"
                )
                try Fleet.Application.Compose.write(#"[{"name":"alpha","sha":""},{"name":"beta","sha":""}]"#, at: "\(work)/heads.json")
                try Fleet.Application.Compose.write(
                    #"[{"name":"alpha","files":1,"deps":[],"platforms":"\#(platforms)"},{"name":"beta","files":1,"deps":[]}]"#,
                    at: "\(work)/graph.json"
                )
                try Fleet.Application.Compose.write(
                    """
                    both=; case "$*" in *fleet/alpha*fleet/beta*) both=1 ;; esac
                    name=beta; case "$*" in *fleet/alpha*) name=alpha ;; esac
                    \(script)
                    printf '{"name":"%s","state":"red","detail":"its sources do not compile: %s"}\\n' $name $name > composed/results.jsonl
                    exit 1
                    """,
                    at: "\(work)/compose.sh"
                )
                try Script.install("#!/bin/sh\nexec /bin/sh \(work)/compose.sh \"$@\"\n", at: "\(work)/rule")
                var run = try Fleet.Application.Sweep.Part.Run(.init(part: "linux-1", work: work, rule: "\(work)/rule", platform: "linux", deadline: deadline, silence: silence))
                run.least = least
                run.now = Fleet.Application.Stage.Tested.clock(from: run.started, spent: "\(work)/spent")
                try await run.divide(fleet: "\(work)/fleet", logs: "\(work)/logs")
                return Swift.Dictionary(uniqueKeysWithValues: run.results.map { ($0.name, $0) })
            }

            @Test func `a build that its halves would lighten leaves them a third of the time`() {
                typealias Run = Fleet.Application.Sweep.Part.Run
                #expect(Run.share(of: 3600, dividing: true, least: 300) == 2400)
                #expect(Run.share(of: 3600, dividing: false, least: 300) == 3600)
                #expect(Run.share(of: 900, dividing: true, least: 300) == 900)
            }

            @Test
            func `a part that tests one repository has the longer deadline, and one run of its tests stays longer under a later one`() {
                let command = Fleet.Application.Sweep.Part(deadline: 3600)
                let one = command.allowed(repositories: 1)
                #expect([one.deadline, one.chunkTimeout, one.alone] == [6000, 3000, 3000])
                let two = command.allowed(repositories: 2)
                #expect([two.deadline, two.chunkTimeout, two.alone] == [3600, 2400, 1800])
                for deadline in [7200, 12600] {
                    let later = Fleet.Application.Sweep.Part(deadline: deadline).allowed(repositories: 1)
                    #expect([later.deadline, later.chunkTimeout, later.alone] == [deadline, 3000, 3000])
                }
            }

            @Test
            func `a part whose build is killed is divided, and each half has a result of its own`() async throws {
                let results = try await Self.results(
                    of: #"""
                        if [ -n "$both" ]; then
                            for name in alpha beta; do printf '{"name":"%s","state":"notrun","detail":"the build was killed (round 1); it may have run out of memory"}\n' $name; done > composed/results.jsonl
                            exit 1
                        fi
                        """#
                )
                #expect(results.mapValues(\.detail) == ["alpha": "its sources do not compile: alpha", "beta": "its sources do not compile: beta"])
            }

            @Test
            func `a part whose build stalls is divided, and each half has a result of its own`() async throws {
                let results = try await Self.results(of: #"if [ -n "$both" ]; then sleep 3600; fi"#, silence: 10)
                #expect(results.mapValues(\.detail) == ["alpha": "its sources do not compile: alpha", "beta": "its sources do not compile: beta"])
            }

            @Test
            func `a build of several repositories that did not end says that the part's time ran out`() {
                let overdue = "the build did not end before the part's deadline: rule: time limit of 3578 s reached"
                let shared = "the build did not end before the part's deadline: the part's time ran out on one build of 6 repositories: rule: time limit of 3578 s reached"
                #expect(Fleet.Application.Sweep.Part.Run.verdictless(overdue, among: 6) == shared)
                #expect(Fleet.Application.Sweep.Part.Run.verdictless(overdue, among: 1) == overdue)
                #expect(Fleet.Application.Sweep.Part.Run.verdictless("rule codes compose failed: x", among: 6) == "rule codes compose failed: x")
            }

            @Test
            func `a half whose turn comes after the time is spent is not built`() async throws {
                let results = try await Self.results(
                    of: #"""
                        if [ -n "$both" ]; then
                            for name in alpha beta; do printf '{"name":"%s","state":"notrun","detail":"the build was killed (round 1); it may have run out of memory"}\n' $name; done > composed/results.jsonl
                            exit 1
                        fi
                        echo 17800 > spent
                        """#
                )
                let details = results.values.map(\.detail)
                #expect(details.count == 2)
                #expect(details.count { $0.hasPrefix("its sources do not compile: ") } == 1)
                #expect(details.contains("the part's time ran out before its build could start"))
            }

            @Test
            func `a half that still builds when the time is spent names the time of the part, not its own build`() async throws {
                let results = try await Self.results(
                    of: #"""
                        if [ -n "$both" ]; then
                            for name in alpha beta; do printf '{"name":"%s","state":"notrun","detail":"the build was killed (round 1); it may have run out of memory"}\n' $name; done > composed/results.jsonl
                            echo 17980 > spent
                            exit 1
                        fi
                        echo 18000 > spent
                        sleep 60
                        """#,
                    least: 1
                )
                let details = results.values.map(\.detail)
                #expect(details.count == 2)
                #expect(details.count { $0.hasPrefix("the part's time ran out before its build ended: ") } == 1)
                #expect(details.contains("the part's time ran out before its build could start"))
            }

            @Test
            func `a first build that has the whole time and does not end names the build`() async throws {
                let results = try await Self.results(of: "echo 10 > spent; sleep 60", deadline: 10, least: 4)
                #expect(results.count == 2)
                #expect(results.values.allSatisfy { $0.detail.hasPrefix("the build did not end before the part's deadline: ") })
            }

            @Test
            func `a fork left out of the graph of its part is built after the others`() async throws {
                let results = try await Self.results(
                    of: #"""
                        if [ -n "$both" ]; then
                            printf '{"name":"alpha","state":"red","detail":"a"}\n{"name":"beta","state":"notrun","detail":"it cannot stand in one graph with the packages beside it: x"}\n' > composed/results.jsonl
                            exit 1
                        fi
                        """#
                )
                #expect(results.mapValues(\.detail) == ["alpha": "a", "beta": "its sources do not compile: beta"])
            }

            @Test
            func `a package for other platforms is offplatform, although its sources do not compile here`() async throws {
                let results = try await Self.results(
                    of: #"""
                        printf '{"name":"alpha","state":"red","detail":"its sources do not compile: alpha"}\n{"name":"beta","state":"green","detail":""}\n' > composed/results.jsonl
                        exit 1
                        """#,
                    alpha: "apple"
                )
                #expect(results["alpha"]?.state == .offplatform)
                #expect(results["alpha"]?.detail == "its inventory row names platforms apple, not linux")
            }

            @Test
            func `no stored result is reused for a package for other platforms`() {
                let nodes: [Fleet.Composition.Plan.Node] = [
                    .init(name: "alpha", kind: nil, files: 1, dependencies: [], platforms: ["apple"]),
                    .init(name: "beta", kind: nil, files: 1, dependencies: []),
                ]
                #expect(Fleet.Application.Sweep.Reuse.reusable(["alpha", "beta"], nodes: nodes, on: "linux-release") == ["beta"])
                #expect(Fleet.Application.Sweep.Reuse.reusable(["alpha", "beta"], nodes: nodes, on: "macos") == ["alpha", "beta"])
            }

            static func absent(
                _ files: [Swift.String: Swift.String],
                manifest: Swift.String,
                on platform: Swift.String = "linux",
                traits: Swift.Bool = true
            ) throws
                -> Fleet.Sweep.Proof?
            {
                let root = "/tmp/rule-sweep-absent-\(Swift.Int.random(in: 0..<1_000_000_000))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Compose.make("\(root)/Tests/Box Tests")
                try Fleet.Application.Compose.write(manifest, at: "\(root)/Package.swift")
                for (name, text) in files { try Fleet.Application.Compose.write(text, at: "\(root)/Tests/Box Tests/\(name)") }
                return try Fleet.Application.Sweep.Part.Run.absent(root, on: platform, traits: traits)
            }

            static let manifest = """
                let package = Package(
                    name: "box",
                    traits: [.trait(name: "Lid"), .trait(name: "On", enabledTraits: ["Inner"]), .trait(name: "Inner"), .default(enabledTraits: ["On"])],
                    targets: [.testTarget(name: "Box Tests")]
                )
                """

            static func test(behind condition: Swift.String) -> Swift.String {
                "import Testing\n#if \(condition)\n    @Test func holds() {}\n#endif\n"
            }

            @Test
            func `a package whose every test file is for another platform has that as its reason`() throws {
                let windows = ["A.swift": Self.test(behind: "os(Windows)"), "B.swift": Self.test(behind: "Lid && os(Windows)")]
                #expect(try Self.absent(windows, manifest: Self.manifest) == .elsewhere)
                #expect(try Self.absent(["A.swift": Self.test(behind: "canImport(SwiftUI)")], manifest: Self.manifest) == .elsewhere)
                #expect(try Self.absent(windows, manifest: Self.manifest, on: "windows") == nil)
                #expect(try Self.absent(windows.merging(["C.swift": "import Testing\n@Test func runs() {}\n"]) { $1 }, manifest: Self.manifest) == nil)
            }

            @Test(arguments: ["Lid", "Lid && !os(Windows)", "Lid && !DEBUG", "Lid || os(Windows)"])
            func `tests that all stand behind a trait off by default have that as their reason`(condition: Swift.String) throws {
                #expect(try Self.absent(["A.swift": Self.test(behind: condition)], manifest: Self.manifest) == .gated)
            }

            @Test(arguments: ["On", "Inner", "!Lid", "Custom", "os(Linux)"])
            func `tests that should run and did not are given no reason`(condition: Swift.String) throws {
                let files = ["A.swift": Self.test(behind: "Lid"), "B.swift": Self.test(behind: condition)]
                #expect(try Self.absent(files, manifest: Self.manifest) == nil)
            }

            @Test
            func `another platform has reasons of its own, one that is unknown and a folder that cannot be told have none`() throws {
                let macos = ["A.swift": Self.test(behind: "os(Linux)")]
                #expect(try Self.absent(macos, manifest: Self.manifest, on: "macos") == .elsewhere)
                #expect(try Self.absent(macos, manifest: Self.manifest, on: "ios") == nil)
                let elsewhere = ["A.swift": Self.test(behind: "os(Windows)")]
                #expect(try Self.absent(elsewhere, manifest: Self.manifest.replacing("Box Tests\")", with: "Box Tests\"), .testTarget(name: \"Gone\")")) == nil)
            }

            @Test
            func `test files that declare no test, and a sweep of every trait, give no reason`() throws {
                #expect(try Self.absent(["A.swift": "import Testing\n#if Lid\n    let a = 1\n#endif\n"], manifest: Self.manifest) == nil)
                #expect(try Self.absent(["A.swift": Self.test(behind: "Lid")], manifest: Self.manifest, traits: false) == nil)
                #expect(try Self.absent([:], manifest: Self.manifest) == nil)
            }
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Part.Run.Test {
        @Test
        func `only the files of a trace are kept, and what cannot be moved or written is said`() async throws {
            let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                try Fleet.Instance.$current.withValue(.tested) {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("", to: "composed/traces/notes.txt")
                    try stage.write("one", to: "composed/traces/trace-1.events")
                    try Fleet.Application.Compose.make("\(stage.root)/logs")
                    #expect(Fleet.Application.Sweep.Part.Run.keep(tracesOf: "\(stage.root)/composed", attempt: 3, in: "\(stage.root)/logs") == ["trace-3-1.events"])
                    try stage.write("two", to: "composed/traces/trace-2.events")
                    #expect(Fleet.Application.Sweep.Part.Run.keep(tracesOf: "\(stage.root)/composed", attempt: 4, in: "\(stage.root)/none") == [])
                    try stage.write("", to: "file")
                    Fleet.Application.Sweep.Part.Run.read([], in: "\(stage.root)/file")
                }
            }
            let lines = Swift.String(decoding: try #require(result).standardOutputContent, as: UTF8.self).split(separator: "\n")
            #expect(lines.filter { $0.hasPrefix("a trace is left out: ") }.count == 1)
            #expect(lines.contains { $0.hasPrefix("what was read of the traces is left out: ") })
        }

        @Test func `a test that is not a call is named as it stands`() {
            #expect(Fleet.Application.Sweep.Part.Run.short("Kit_Tests.Suite/name") == "Kit_Tests.Suite/name")
        }

        @Test
        func `a test file is set aside only where each file that does not compile is a test`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(Fleet.Application.Stage.Tested.tested, to: "checkout/Package.swift")
            try stage.write("public let a = 1\n", to: "checkout/Sources/P/P.swift")
            try stage.write("import Testing\n", to: "checkout/Tests/P Tests/A.swift")
            let laid = "\(stage.root)/laid"
            func set(aside file: Swift.String) throws -> [Swift.String] {
                try stage.write("\(laid)/\(file):1:8: error: no such module 'Combine'\n", to: "logs/build-1.log")
                return try Fleet.Application.Sweep.Part.Run.uncompiled(in: "\(stage.root)/logs", of: "\(stage.root)/checkout", laid: laid)
            }
            #expect(try set(aside: "Tests/P Tests/A.swift") == ["Tests/P Tests/A.swift"])
            #expect(try set(aside: "Sources/P/P.swift") == [])
        }
    }
#endif
