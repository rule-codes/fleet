#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Fork
    import Testing

    @Suite struct `Fleet.Fork.Eval Tests` {
        typealias Measure = Fleet.Fork.Eval.Measure
        typealias Amounts = Fleet.Fork.Eval.Amounts
        typealias Harness = Fleet.Fork.Eval.Harness
        typealias Reached = Fleet.Fork.Eval.Reached
        typealias Listed = Fleet.Fork.Eval.Suite

        static func measure(_ suite: Swift.String = "a", _ metric: Fleet.Fork.Eval.Metric = .allocations, from before: Swift.Int, to after: Swift.Int) -> Measure {
            .init(suite: suite, metric: metric, before: before, after: after)
        }

        static func eval(_ measures: [Measure], load: Fleet.Fork.Eval.Load = .tests) -> Fleet.Fork.Eval {
            .init(
                subject: .init(repository: .init(owner: "o", name: "f"), revision: Git.Object.ID(rawValue: "b000000000000000000000000000000000000000")!, upstream: "u", matches: "1.0.0"),
                baseline: "a",
                platform: "linux",
                load: load,
                seconds: 9,
                measures: measures,
                unmeasured: [.init(suite: "z", reason: "the time was up")]
            )
        }

        @Test
        func `both sides stand in the report with the load they were given`() {
            let json = Self.eval([Self.measure(from: 10, to: 25)]).json
            #expect(json["sha"] == "b000000000000000000000000000000000000000")
            #expect(json["baseline"] == "a")
            #expect(json["load"] == "tests")
            #expect(json["measures"][0]["before"] == 10)
            #expect(json["measures"][0]["after"] == 25)
            #expect(json["unmeasured"][0]["reason"] == "the time was up")
        }

        @Test
        func `a count whose own spread reaches the difference is not steady, and its spread is said`() throws {
            let measure = Self.measure("keys", .instructions, from: 410, to: 1_274)
            let unsteady = try #require(Fleet.Fork.Eval.Unsteady(measure, before: [1_298, 700], after: [482, 900]))
            #expect(unsteady.before == 410...1_298)
            #expect(unsteady.after == 482...1_274)
            #expect(unsteady.said == "keys: instructions 482 to 1274, 410 to 1298 in the original")
            var eval = Self.eval([])
            eval.unsteady = [unsteady]
            #expect(eval.gaps.isEmpty)
            #expect(eval.json["measures"].array?.isEmpty == true)
            #expect(eval.json["unmeasured"][1]["suite"] == "keys")
        }

        @Test
        func `a count that stands above the spread of both sides, or spreads within the limit, is steady`() {
            #expect(Fleet.Fork.Eval.Unsteady(Self.measure(from: 100, to: 250), before: [101, 100], after: [252, 250]) == nil)
            #expect(Fleet.Fork.Eval.Unsteady(Self.measure(from: 100, to: 105), before: [100, 101], after: [100, 101]) == nil)
            #expect(Fleet.Fork.Eval.Unsteady(Self.measure(from: 1_000, to: 1_040), before: [1_000, 1_040], after: [1_000, 1_040]) == nil)
            #expect(Fleet.Fork.Eval.Unsteady(Self.measure(from: 100, to: 100), before: [100], after: [100]) == nil)
        }

        @Test
        func `a gap is a count more than a twentieth above the original's, and time is never one`() {
            let eval = Self.eval([
                Self.measure("near", from: 100, to: 105), Self.measure("far", from: 100, to: 250), Self.measure("none", .instructions, from: 0, to: 3), Self.measure("slow", .wall, from: 1, to: 900),
                Self.measure("slow", .cpu, from: 1, to: 900), Self.measure("less", from: 100, to: 1),
            ])
            #expect(eval.gaps.map(\.suite) == ["none", "far"])
            #expect(eval.gaps.map(\.factor) == [3_000, 2_500])
            #expect(Measure.times(2_059) == "×2.05")
            #expect(Self.measure(from: 0, to: 0).factor == 1_000)
        }

        @Test
        func `a count above the lowest ratio census holds under the same load on the same platform is worse than reached`() {
            func row(_ suite: Swift.String, _ metric: Swift.String = "allocations", platform: Swift.String = "linux", load: Swift.String = "tests", reached: Swift.Int) -> JSON {
                .object([
                    ("suite", .string(suite)), ("metric", .string(metric)), ("platform", .string(platform)), ("load", .string(load)), ("reached", .number(reached)),
                ])
            }
            let held = JSON.object([
                (
                    "measures",
                    .array([
                        row("worse", reached: 1_200), row("same", reached: 2_000), row("mac", platform: "macos", reached: 1_000), row("load", load: "benchmarks", reached: 1_000),
                        row("time", "wall", reached: 1_000),
                        .object([("suite", "bare"), ("metric", "allocations"), ("platform", "linux")]),
                    ])
                )
            ])
            let reached = Reached(comparison: held, on: "linux", under: .tests)
            let found = reached.worse(in: [
                Self.measure("worse", from: 100, to: 200), Self.measure("same", from: 100, to: 209), Self.measure("mac", from: 100, to: 200), Self.measure("load", from: 100, to: 200),
                Self.measure("time", .wall, from: 100, to: 200), Self.measure("bare", from: 100, to: 200), Self.measure("new", from: 100, to: 200),
            ])
            #expect(found.map(\.measure.suite) == ["worse"])
            #expect(found.map(\.reached) == [1_200])
            #expect(Reached(comparison: .null, on: "linux", under: .tests).worse(in: [Self.measure(from: 1, to: 9)]).isEmpty)
        }

        @Test
        func `a benchmark that one side lacks, or a metric that one side lacks, is no measure`() {
            let before = ["a": Amounts([.allocations: 4, .instructions: 9]), "b": Amounts([.allocations: 1])]
            let after = ["a": Amounts([.allocations: 6]), "c": Amounts([.allocations: 1])]
            #expect(Measure.all(before: before, after: after) == [Self.measure(from: 4, to: 6)])
        }

        @Test
        func `a side with nothing above what a run of no test costs is no measure`() {
            let before = ["idle": Amounts([.allocations: 0, .cpu: 0, .wall: 0]), "short": Amounts([.allocations: 7, .instructions: 0, .cpu: 0, .wall: 5])]
            let after = ["idle": Amounts([.allocations: 9, .cpu: 4, .wall: 3]), "short": Amounts([.allocations: 6, .instructions: 8, .cpu: 2, .wall: 4])]
            #expect(Measure.all(before: before, after: after) == [Self.measure("short", from: 7, to: 6), Self.measure("short", .wall, from: 5, to: 4)])
            #expect(Measure.all(before: ["none": Amounts([.allocations: 0, .cpu: 3])], after: ["none": Amounts([.allocations: 0, .cpu: 2])]).map(\.metric) == [.allocations, .cpu])
        }

        @Test
        func `the counts of every process of a run are added, less what a run of nothing costs`() throws {
            let run = "{\"allocations\":50,\"instructions\":0,\"cpu\":9,\"wall\":8}\nnoise\n{\"allocations\":30,\"instructions\":0,\"cpu\":1,\"wall\":2}\n"
            let amounts = try #require(Amounts(probe: run))
            #expect(amounts.values == [.allocations: 80, .cpu: 10, .wall: 10])
            #expect(amounts.less(.init([.allocations: 20, .wall: 30])).values == [.allocations: 60, .wall: 0])
            #expect(amounts.less(.init([.allocations: 20]), over: 20).values == [.allocations: 3])
            #expect(Amounts(probe: "nothing") == nil)
        }

        @Test
        func `allocations below what a run of nothing makes are no count, and as many are a count of none`() {
            let floor = Amounts([.allocations: 900, .cpu: 10])
            let below = Amounts([.allocations: 880, .cpu: 48]).less(floor)
            #expect(below.values == [.cpu: 38])
            #expect(Measure.all(before: ["a": below], after: ["a": below]).map(\.metric) == [.cpu])
            let level = Amounts([.allocations: 900, .cpu: 48]).less(floor)
            #expect(Measure.all(before: ["a": level], after: ["a": level]).map(\.metric) == [.allocations, .cpu])
        }

        @Test
        func `valgrind's counts of a program and its children are added`() {
            let said = "==7== I refs:        194,071\n==5== D refs: 9\n==5== I   refs:      68,180\n"
            #expect(Amounts.instructions(valgrind: said) == 262_251)
            #expect(Amounts.instructions(valgrind: "valgrind: the 'impossible' happened:") == nil)
        }

        @Test
        func `package-benchmark's thresholds and swift-collections-benchmark's results are read`() {
            let thresholds = "{\n \"cpuTotal\" : 11, \"mallocBytesCount\" : 7, \"mallocCountTotal\" : 0, \"wallClock\" : 12\n}"
            #expect(Amounts(thresholds: thresholds)?.values == [.allocations: 0, .cpu: 11, .wall: 12])
            let results = "{\"version\":1,\"tasks\":[{\"results\":{\"1024\":[[0,17562842132000000],[0,9000000000]]},\"title\":\"a\"}]}"
            #expect(Amounts.nanoseconds(collections: results) == 9)
        }

        @Test
        func `a manifest's benchmark targets are found with what runs them`() {
            func manifest(_ dependency: Swift.String, _ targets: Swift.String) -> Swift.String {
                "let package = Package(name: \"a\", dependencies: [\(dependency)], targets: [\(targets)])"
            }
            let timed = Harness.found(
                in: manifest(
                    ".package(url: \"https://github.com/ordo-one/package-benchmark.git\", from: \"1.0.0\")",
                    ".executableTarget(name: \"Coding\", dependencies: [.product(name: \"Benchmark\", package: \"package-benchmark\")]), .executableTarget(name: \"tool\")"
                )
            )
            #expect(timed?.harness == .benchmark)
            #expect(timed?.targets == ["Coding"])
            let collections = Harness.found(
                in: manifest(".package(url: \"https://github.com/apple/swift-collections-benchmark\", from: \"0.0.2\")", ".executableTarget(name: \"benchmark\")")
            )
            #expect(collections?.harness == .collections)
            let plain = Harness.found(in: manifest(".package(path: \"../a\")", ".executableTarget(name: \"Timed\", path: \"Benchmarks/Timed\"), .executableTarget(name: \"tool\")"))
            #expect(plain?.harness == .plain)
            #expect(plain?.targets == ["Timed"])
            #expect(Harness.found(in: manifest("", ".target(name: \"Benchmark\"), .executableTarget(name: \"tool\")")) == nil)
        }

        @Test
        func `a manifest is raised to the macOS of the forks, whatever it states, and one without a package stays as it is`() {
            for platforms in ["", ", platforms: [.iOS(.v13), .macOS(.v15)]"] {
                let manifest = "let package = Package(name: \"a\"\(platforms))\n"
                #expect(Harness.raised(manifest) == "\(manifest)\npackage.platforms = [.macOS(\"27.0\")]\n")
            }
            #expect(Harness.raised("// no package") == "// no package")
        }

        @Test
        func `only the tasks on a type that the original declares are measured`() {
            let listed = "Deque<Int> append\nstd::vector push_back\nArray<Int> append\nBitSet insert\n"
            #expect(Harness.tasks(listed, of: ["public struct Deque<Element> {}", "struct BitSet: Sendable {}", "extension Array {}"]) == ["Deque<Int> append", "BitSet insert"])
        }

        @Test
        func `instructions are counted of the slowest task first, and of each task census holds a count of`() {
            let held = JSON.object([
                ("measures", .array([.object([("suite", "known"), ("metric", "instructions"), ("platform", "linux"), ("load", "benchmarks"), ("reached", 1_000)])]))
            ])
            let measures = [
                Self.measure("known", .wall, from: 10, to: 9), Self.measure("near", .wall, from: 10, to: 12), Self.measure("slow", .wall, from: 10, to: 20),
                Self.measure("slowest", .wall, from: 10, to: 90), Self.measure("many", from: 1, to: 9),
            ]
            #expect(Measure.slower(measures, known: .init(comparison: held, on: "linux", under: .benchmarks)) == ["slowest", "slow", "known"])
        }

        @Test
        func `each suite of the listed tests is measured by itself, in the library that runs it`() {
            let listed = """
                Building for production...
                A_Tests.Coding/testDecode
                A_Tests.Coding/testEncode
                A_Tests.Suite/works()
                A_Tests.Suite/`a name of words`()
                A_Tests.alone()
                Build complete! (0.1s)
                """
            let suites = Listed.all(listed: listed, runner: "A_Tests")
            #expect(suites.map(\.name) == ["A_Tests.Coding", "A_Tests.Suite", "A_Tests"])
            #expect(suites.map(\.library) == [.xctest, .testing, .testing])
            #expect(suites.map(\.runner) == ["A_Tests", "A_Tests", "A_Tests"])
            #expect(suites[1].pattern == "^A_Tests\\.Suite/")
            #expect(suites[2].pattern == "^A_Tests\\.[^/]+\\(")
        }

        @Test func `a suite in an extension of another module's type is listed with the runner that holds it`() throws {
            let line = "(extension in Kit):Kit.Box/Inside/inBox()"
            let suites = Listed.all(listed: "\(line)\nSwift.Int/Test/b()\nwarning: see a.b (c)", runner: "A_Tests")
            #expect(suites.map(\.name) == ["(extension in Kit):Kit.Box", "Swift.Int"])
            #expect(suites.map(\.runner) == ["A_Tests", "A_Tests"])
            #expect(suites[0].floor == "A_Tests swift-testing")
            #expect(try Regex(suites[0].pattern).firstMatch(in: line) != nil)
            let other = Listed(name: "Swift.Int", library: .testing, runner: "B_Tests")
            let labels = Listed.labels(suites + [other])
            #expect(labels[suites[0]] == "(extension in Kit):Kit.Box")
            #expect(labels[suites[1]] == "Swift.Int in A_Tests")
            #expect(labels[other] == "Swift.Int in B_Tests")
        }

        static let huge = "9223372036854775807"

        @Test func `counts whose sum is larger than a number can be are no count`() {
            #expect(Amounts(probe: "{\"cpu\":\(Self.huge)}\n{\"cpu\":1}") == nil)
            #expect(Amounts(probe: "{\"cpu\":\(Self.huge)}")?.values == [.cpu: .max])
            #expect(Amounts.instructions(valgrind: "==1== I refs: \(Self.huge)\n==2== I refs: 1\n==3== I refs: 1") == nil)
            #expect(Amounts.nanoseconds(collections: "{\"tasks\":[{\"results\":{\"1\":[[\(Self.huge),0],[9223372036,\(Self.huge)],[2,5000000000]]}}]}") == 2_000_000_005)
        }

        @Test func `what a tool writes that holds no count gives none`() {
            for text in ["no json", "[]", "{}", "{\"cpuTotal\":0}"] { #expect(Amounts(thresholds: text) == nil, "\(text)") }
            for text in ["no json", "{}", "{\"tasks\":[{}]}", "{\"tasks\":[{\"results\":{\"1\":2,\"2\":[[1],[\"a\",1]]}}]}"] {
                #expect(Amounts.nanoseconds(collections: text) == nil, "\(text)")
            }
            #expect(Amounts(probe: "{\"cpu\":0,\"wall\":-1}") == nil)
            #expect(Amounts.instructions(valgrind: "==7== I refs: none\n==7== D refs: 9\nI refs: 9") == nil)
        }

        @Test func `the least of two runs holds the smaller of each count`() {
            let least = Amounts([.cpu: 4, .wall: 9]).least(.init([.cpu: 5, .wall: 8, .allocations: 1]))
            #expect(least.values == [.cpu: 4, .wall: 8, .allocations: 1])
        }

        @Test func `a difference larger than a number can be, and a run of no passes, are no count`() {
            #expect(Amounts([.cpu: .max, .wall: 5]).less(.init([.cpu: -1, .wall: 2])).values == [.wall: 3])
            #expect(Amounts([.cpu: 5]).less(.init([.cpu: 1]), over: 0).values.isEmpty)
        }

        @Test func `a count of nothing is a measure of allocations alone, and only where the run spent time`() {
            #expect(Amounts([.allocations: 0, .cpu: 1]).measured(.allocations) == 0)
            #expect(Amounts([.allocations: 0, .cpu: 0]).measured(.allocations) == nil)
            #expect(Amounts([.instructions: 0, .cpu: 1]).measured(.instructions) == nil)
        }

        @Test func `a factor is found for the largest counts, and is the largest number where it would pass that`() {
            #expect(Self.measure(from: .max / 2, to: .max).factor == 2_000)
            #expect(Self.measure(from: 1, to: .max).factor == .max)
            #expect(Self.measure(from: 4, to: 9_223_372_036_854_776).factor == 2_305_843_009_213_694_000)
        }

        @Test func `a bound far above what is reached leaves a measure as good as before`() {
            let row = JSON.object([("suite", "a"), ("metric", "allocations"), ("platform", "linux"), ("load", "tests"), ("reached", .number(Swift.Int.max))])
            let reached = Reached(comparison: .object([("measures", .array([row]))]), on: "linux", under: .tests)
            #expect(reached.worse(in: [Self.measure(from: 1, to: 9)]).isEmpty)
        }

        @Test func `a measure is said with its unit and its factor, and a load with what it is`() {
            #expect(Self.measure(from: 100, to: 205).said == "a: 205 allocations, 100 in the original (×2.05)")
            #expect(Self.measure("b", .wall, from: 10, to: 15).said == "b: 15 ns of wall time, 10 in the original (×1.50)")
            #expect(
                Fleet.Fork.Eval.Load.allCases.map(\.said) == ["the original's own benchmarks", "the fork's own load", "the original's tests, a weak load"]
            )
        }

        @Test func `a line that names no suite is none, and a suite named twice has one label`() {
            #expect(Listed.all(listed: ".start\nno dot\nA B.c()\nFile.swift\nA.B/c d\nA.B/c", runner: "R").map(\.name) == ["A.B"])
            let suite = Listed(name: "A.B", library: .xctest, runner: "R")
            #expect(Listed.labels([suite, suite]) == [suite: "A.B in R"])
        }
    }
#endif
