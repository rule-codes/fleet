#if Command
    import Fleet_Command_Test_Support
    import Command
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Benchmark Tests` {
        typealias Benchmark = Fleet.Application.Benchmark

        static let steady = [100.0, 101, 102, 99, 100]

        static func round(_ before: [Swift.Double], _ after: [Swift.Double]) -> Benchmark.Result.Round {
            (before.map { ["pause": $0] }, after.map { ["pause": $0] })
        }

        static func verdicts(_ rounds: Benchmark.Result.Round...) -> [Benchmark.Verdict] {
            Benchmark.Result.judged(rounds).map(\.verdict)
        }

        @Test func `a benchmark is slower when its median is more than 5% higher and no run overlaps`() {
            #expect(Self.verdicts(Self.round(Self.steady, [110, 111, 109, 112, 110])) == [.slower])
            #expect(Self.verdicts(Self.round([110, 111, 109, 112, 110], Self.steady)) == [.faster])
        }

        @Test func `a benchmark whose median moves by 5% or less is the same`() {
            #expect(Self.verdicts(Self.round(Self.steady, Self.steady)) == [.same])
            #expect(Self.verdicts(Self.round(Self.steady, [105, 105, 105, 105, 105])) == [.same])
        }

        @Test func `a benchmark whose runs overlap is noisy`() {
            #expect(Self.verdicts(Self.round(Self.steady, [102, 130, 140, 135, 120])) == [.noisy])
            #expect(Self.verdicts(Self.round([102, 130, 140, 135, 120], Self.steady)) == [.noisy])
        }

        @Test func `a benchmark that is slower in one set of runs and not in the next is noisy`() {
            let slow = Self.round(Self.steady, [110, 111, 109, 112, 110])
            #expect(Self.verdicts(slow, Self.round(Self.steady, Self.steady)) == [.noisy])
            #expect(Self.verdicts(slow, slow) == [.slower])
        }

        @Test func `a benchmark that one side lacks is named and not judged`() {
            let results = Benchmark.Result.judged([([["old": 1, "kept": 2]], [["new": 3, "kept": 2]])])
            #expect(results.map(\.name) == ["kept", "new", "old"])
            #expect(results.map(\.verdict) == [.same, .missing, .missing])
            #expect(results[1].line == "only on one side\tnew\tabsent\t3.0 ns (3.0...3.0)\t-")
        }

        @Test func `only a judged benchmark makes the state green`() {
            let judged = Benchmark.Result.judged([Self.round(Self.steady, Self.steady)])
            let slower = Benchmark.Result.judged([Self.round(Self.steady, [200])])
            let missing = Benchmark.Result.judged([([["old": 1]], [[:]])])
            #expect([[], missing, judged, slower].map { Benchmark.state(of: $0).name } == ["empty", "empty", "green", "red"])
            #expect([[], missing, judged, slower].map { Benchmark.state(of: $0).code } == [2, 2, 0, 1])
        }

        @Test func `the results are read from the lines the tests print`() {
            let output = """
                Test run started.
                benchmark timer armed: and cancelled: 512.5 ns per operation, median of 10 runs of 1000
                benchmark pause: 1.5e6 ns per operation, median of 10 runs of 20
                benchmark setup took a while
                benchmark without a unit: 5
                benchmark: 1 ns per operation
                benchmark nameless 1 ns per operation
                benchmark no number: fast ns per operation
                benchmark not decimal: 0x10 ns per operation
                benchmark empty:  ns per operation
                pause: 3 ns per operation
                > benchmark late: 7 ns per operation
                """
            #expect(Benchmark.Runs.measured(in: output) == ["timer armed: and cancelled": 512.5, "pause": 1_500_000, "late": 7])
        }

        @Test func `the median, the least and the most do not depend on the order of the runs`() throws {
            let odd = try #require(Benchmark.Runs([3, 1, 2]))
            #expect([odd.least, odd.median, odd.most] == [1, 2, 3])
            let even = try #require(Benchmark.Runs([8, 1, 2, 4]))
            #expect([even.least, even.median, even.most] == [1, 3, 8])
            #expect(Benchmark.Runs([]) == nil)
        }

        @Test func `a line and an object show each side and the change of the median`() throws {
            let slower = try #require(Benchmark.Result.judged([Self.round(Self.steady, [110, 111, 109, 112, 110])]).first)
            #expect(slower.line == "slower\tpause\t100.0 ns (99.0...102.0)\t110.0 ns (109.0...112.0)\t+10.0%")
            let faster = try #require(Benchmark.Result.judged([Self.round([100], [50])]).first)
            #expect(faster.line == "faster\tpause\t100.0 ns (100.0...100.0)\t50.0 ns (50.0...50.0)\t-50.0%")
            let still = try #require(Benchmark.Result.judged([Self.round([0], [0])]).first)
            #expect(still.line == "same\tpause\t0.0 ns (0.0...0.0)\t0.0 ns (0.0...0.0)\t-")
            let new = try #require(Benchmark.Result.judged([([[:]], [["pause": 1.5]])]).first)
            #expect(new.json.serialize() == #"{"benchmark":"pause","verdict":"only on one side","before":null,"after":{"median":1.5,"least":1.5,"most":1.5,"runs":1}}"#)
        }

        @Test func `a time past every number is null in the object`() throws {
            let past = try #require(Benchmark.Result.judged([Self.round([.infinity], [])]).first)
            #expect(past.json["before"].serialize() == #"{"median":null,"least":null,"most":null,"runs":1}"#)
        }

        @Test func `the command takes a commit, a filter and a build folder, and has a default for each but the commit`() throws {
            let plain = try Command.parse(Benchmark.self, from: [], initial: .init())
            #expect([plain.against, plain.filter, plain.build] == ["", "[Bb]enchmark", ".build"])
            #expect(!plain.json)
            let stated = try Command.parse(Benchmark.self, from: ["--against", "origin/main", "--filter", "Speed", "--build", "out", "--json"], initial: .init())
            #expect([stated.against, stated.filter, stated.build] == ["origin/main", "Speed", "out"])
            #expect(stated.json)
            #expect(Benchmark.configuration.discussion.contains("5 times each"))
        }

        @Test func `a benchmark that one of two sets lacks is only on one side`() {
            #expect(Self.verdicts(Self.round([100], [200]), Self.round([100], [])) == [.missing])
            #expect(Benchmark.Verdict(rounds: []) == .missing)
        }
    }

    #if !os(Windows)
        extension `Fleet.Application.Benchmark Tests` {
            static func scene(before: Swift.String, after: Swift.String) async throws -> (scene: Scene, before: Swift.String, after: Swift.String) {
                let scene = try Scene()
                try scene.write(before, at: "kit/numbers")
                try await scene.run(["git", "init", "--quiet", "--initial-branch", "main"], in: "kit")
                let old = try await scene.commit("kit")
                try scene.write(after, at: "kit/numbers")
                let new = try await scene.commit("kit")
                try scene.write("not committed", at: "kit/numbers")
                try await scene.program(
                    "swift",
                    """
                    all="$*"
                    while [ "$1" != --package-path ]; do shift; done
                    echo "$all" | sed "s|$2|$(basename "$(dirname "$2")")|" >> '\(scene.root)/asked'
                    case "$all" in
                    build*)
                      [ -e "$2/unbuilt" ] && { echo 'error: no such module'; exit 1; }
                      [ -e "$2/Package.resolved" ] && cp "$2/Package.resolved" '\(scene.root)/taken'
                      echo pins > "$2/Package.resolved" ;;
                    *) cat "$2/numbers"; grep -q 'ns per operation' "$2/numbers" ;;
                    esac
                    """
                )
                return (scene, old, new)
            }

            static func ended(
                _ scene: Scene,
                with code: ExitTest.Condition,
                against: Swift.String = "HEAD~1",
                json: Swift.Bool = false
            ) async throws -> (out: Swift.String, err: Swift.String) {
                let result = await #expect(processExitsWith: code, observing: [\.standardOutputContent, \.standardErrorContent]) {
                    [scene = scene as Scene, against = against as Swift.String, json = json as Swift.Bool] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("kit")
                        var benchmark = Benchmark()
                        benchmark.against = against
                        benchmark.json = json
                        try await benchmark.run()
                    }
                }
                let ended = try #require(result)
                return (Swift.String(decoding: ended.standardOutputContent, as: UTF8.self), Swift.String(decoding: ended.standardErrorContent, as: UTF8.self))
            }

            static func line(_ name: Swift.String, _ value: Swift.String) -> Swift.String { "benchmark \(name): \(value) ns per operation, median of 10 runs\n" }

            @Test(.hang) func `a slower commit is measured a second time and ends with 1`() async throws {
                let (scene, before, after) = try await Self.scene(before: Self.line("pause", "100"), after: Self.line("pause", "120"))
                defer { scene.remove() }
                let ended = try await Self.ended(scene, with: .exitCode(1))
                #expect(
                    ended.out == """
                        slower\tpause\t100.0 ns (100.0...100.0)\t120.0 ns (120.0...120.0)\t+20.0%
                        red: \(after.prefix(12)) against \(before.prefix(12)): 1 benchmarks judged, 1 slower, 0 faster, 0 same, 0 noisy; 0 only on one side

                        """
                )
                let asked = try scene.text("asked").split(separator: "\n").map { Swift.String($0) }
                let settings = "-c release --enable-all-traits -Xswiftc -enable-testing"
                #expect(asked.prefix(2) == ["build --build-tests --package-path before \(settings)", "build --build-tests --package-path after \(settings)"])
                let runs = ["before", "after"].map { "test --skip-build --no-parallel --filter [Bb]enchmark --package-path \($0) \(settings)" }
                let set = [runs[0], runs[1], runs[1], runs[0], runs[0], runs[1], runs[1], runs[0], runs[0], runs[1]]
                #expect(Swift.Array(asked.dropFirst(2)) == set + set)
                #expect(try scene.text("taken") == "pins\n")
            }

            @Test(.hang) func `a commit that is not slower is measured once and ends with 0`() async throws {
                let (scene, before, after) = try await Self.scene(before: Self.line("pause", "100"), after: Self.line("pause", "100") + Self.line("new", "1"))
                defer { scene.remove() }
                let ended = try await Self.ended(scene, with: .exitCode(0), json: true)
                #expect(
                    ended.out == """
                        {"benchmark":"new","verdict":"only on one side","before":null,"after":{"median":1.0,"least":1.0,"most":1.0,"runs":5}}
                        {"benchmark":"pause","verdict":"same","before":{"median":100.0,"least":100.0,"most":100.0,"runs":5},"after":{"median":100.0,"least":100.0,"most":100.0,"runs":5}}
                        {"state":"green","before":"\(before)","after":"\(after)","slower":0,"faster":0,"same":1,"noisy":0,"only on one side":1}

                        """
                )
                #expect(try scene.text("asked").split(separator: "\n").count == 12)
            }

            @Test(.hang, arguments: ["no tests found\n", "No matching test cases were run\n"])
            func `a package without a benchmark is empty`(_ said: Swift.String) async throws {
                let (scene, _, _) = try await Self.scene(before: said, after: said)
                defer { scene.remove() }
                let ended = try await Self.ended(scene, with: .exitCode(2))
                #expect(ended.out == "empty: no test that matches [Bb]enchmark prints a line \"benchmark <name>: <number> ns per operation\"\n")
            }

            @Test(.hang) func `what keeps the command from measuring is said, and it ends with 2`() async throws {
                let (scene, _, _) = try await Self.scene(before: "Test pause() failed\n", after: "")
                defer { scene.remove() }
                #expect(try await Self.ended(scene, with: .exitCode(2), against: "").err == "rule codes benchmark: --against names no commit\n")
                #expect(try await Self.ended(scene, with: .exitCode(2), against: "gone").err == "rule codes benchmark: gone names no commit here\n")
                #expect(try await Self.ended(scene, with: .exitCode(2)).err.hasSuffix("before/kit do not pass: Test pause() failed\n"))
                try scene.write("", at: "kit/unbuilt")
                try await scene.commit("kit")
                try await scene.commit("kit")
                #expect(try await Self.ended(scene, with: .exitCode(2)).err.hasSuffix("before/kit do not build: error: no such module\n"))
            }

            @Test func `a commit that cannot be written out is named`() async throws {
                let scene = try Scene()
                defer { scene.remove() }
                let error = await #expect(throws: Fleet.Error.self) { try await Benchmark.Side(root: "\(scene.root)/side", filter: "").extract("no commit") }
                #expect(error?.description.hasPrefix("cannot write out no commit: ") == true)
            }
        }
    #endif
#endif
