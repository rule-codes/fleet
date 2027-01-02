#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import JSON
    import Fleet
    import Fleet_Fork
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Fork.Eval Tests` {
        typealias Eval = Fleet.Application.Fork.Eval

        @Test
        func `a repository is named by the last part of its address, without .git`() {
            #expect(Eval.name(of: "https://github.com/a/swift-m.git") == "swift-m")
            #expect(Eval.name(of: "https://github.com/a/m") == "m")
            #expect(Eval.name(of: "m") == "m")
            #expect(Eval.name(of: "").isEmpty)
        }

        @Test
        func `suites left out for one reason are said once, in the order of the reasons`() {
            #expect(Eval.said([]).isEmpty)
            let said = Eval.said([
                .init(suite: "a", reason: "late"), .init(suite: "b", reason: "no count"), .init(suite: "c", reason: "late"), .init(suite: "d", reason: "late"),
            ])
            #expect(said == "a and 2 more: late; b: no count")
        }

        @Test
        func `what a program said last is its first errors, or else its last three lines`() {
            typealias Counter = Eval.Counter
            #expect(Counter.tail("a\nb\n\nc\nd\n") == "b c d")
            #expect(Counter.tail("a\nerror: 1\nerror: 2\nerror: 3\nerror: 4\nb") == "error: 1 error: 2 error: 3")
        }

        @Test
        func `a result gives its value, or its error`() throws {
            #expect(try Fleet.Application.given(.success(3)) == 3)
            #expect(throws: Fleet.Error.self) { try Fleet.Application.given(Swift.Result<Swift.Int, Fleet.Error>.failure(.process("no"))) }
        }

        @Test
        func `a count that is not steady is said before what was not measured and the totals`() throws {
            typealias Measure = Fleet.Fork.Eval.Measure
            let measure = Measure(suite: "keys", metric: .instructions, before: 410, after: 1_274)
            var eval = Fleet.Fork.Eval(
                subject: .init(repository: .init(owner: "o", name: "f"), revision: try #require(.init(rawValue: Swift.String(repeating: "b", count: 40))), upstream: "u", matches: "1.0.0"),
                baseline: "a",
                platform: "linux",
                load: .tests,
                seconds: 9,
                measures: [],
                unmeasured: [.init(suite: "z", reason: "the time was up")]
            )
            eval.unsteady = [try #require(Fleet.Fork.Eval.Unsteady(measure, before: [1_298, 700], after: [482, 900]))]
            let lines = Eval.lines(of: eval, worse: [])
            #expect(lines.prefix(2) == ["not steady: keys: instructions 482 to 1274, 410 to 1298 in the original", "not measured: z: the time was up"])
            #expect(lines.last?.contains("1 not steady, 1 not measured, in 9 s") == true)
        }

        @Test
        func `once the time is up no program is started`() async {
            let counter = Eval.Counter(library: "", records: "", valgrind: false, end: .now)
            do throws(Fleet.Error) {
                _ = try await counter.run(["no such program"])
                Issue.record("a program ran after the time was up")
            } catch {
                #expect("\(error)".contains("the time was up"))
            }
        }

        @Test
        func `once the time is up no test build is started`() async throws {
            let directory = File.Directory(try Fleet.Application.Compose.path("no such folder"))
            do throws(Fleet.Error) {
                _ = try await Fleet.Application.Fork.Oracle.compile(directory, at: "", roots: [:], tests: [], log: "", until: .now)
                Issue.record("a build started after the time was up")
            } catch {
                #expect("\(error)".contains("the time was up"))
            }
        }

        @Test
        func `a suite whose runner was not built is refused by the runner's name`() throws {
            typealias Runner = Eval.Runner
            let suite = Fleet.Fork.Eval.Suite(name: "M.A", library: .testing, runner: "M")
            #expect(try Runner.program(of: suite, in: ["M": "/b/M"], xctest: "x", testing: "t").contains("^M\\.A/"))
            do throws(Fleet.Error) {
                _ = try Runner.program(of: suite, in: ["N": "/b/N"])
                Issue.record("a runner that was not built was run")
            } catch {
                #expect("\(error)".contains("no built tests of M"))
            }
        }

        @Test
        func `the packages that stand on a fork are found through each other, and no fork is one of them`() {
            func manifest(_ urls: Swift.String...) -> Swift.String {
                "let package = Package(name: \"a\", dependencies: [\(urls.map { ".package(url: \"https://github.com/\($0)\", from: \"1.0.0\")" }.joined(separator: ", "))])"
            }
            let manifests = [
                "package-benchmark": manifest("apple/swift-system.git", "o/TextTable.git"), "TextTable": manifest(), "over": manifest("ordo-one/Package-Benchmark"),
                "swift-system": manifest("rule-forks/swift-atomics"), "swift-atomics": manifest(), "user": manifest("a/m"),
            ]
            let forks = ["https://github.com/rule-forks/swift-system", "https://github.com/rule-forks/swift-atomics"]
            #expect(Eval.Sides.above(forks, in: manifests) == ["over", "package-benchmark"])
            #expect(Eval.Sides.above(["/work/fork/m"], in: manifests) == ["user"])
            #expect(Eval.Sides.above([], in: manifests).isEmpty)
        }

        #if !os(Windows)
            typealias Measured = Fleet.Application.Stage.Measured

            static func benchmarks(_ dependency: Swift.String = "", product: Swift.String = "") -> Swift.String {
                """
                // swift-tools-version: 6.0
                import PackageDescription
                let package = Package(
                    name: "benchmarks",
                    platforms: [.macOS(.v13)],
                    dependencies: [.package(path: "../")\(dependency)],
                    targets: [.executableTarget(name: "KitBenchmarks", dependencies: [\(product)]), .executableTarget(name: "GoneBenchmarks")]
                )

                """
            }

            static let collections = benchmarks(#", .package(url: "https://github.com/apple/swift-collections-benchmark", from: "0.0.1")"#)

            static let package = benchmarks(
                #", .package(url: "https://github.com/ordo-one/package-benchmark", from: "1.0.0")"#,
                product: #".product(name: "Benchmark", package: "package-benchmark")"#
            )

            @Test(.hang)
            func `the original's plain benchmark programs run on both sides, a gap is named, and what gave no count is too`() async throws {
                let measured = try await Measured(
                    original: ["Benchmarks/Package.swift": Self.benchmarks(), "Benchmarks/Package.resolved": "{}"],
                    fork: ["Benchmarks/Package.swift": "// the fork's own\n"],
                    programs: ["KitBenchmarks": Measured.counting]
                )
                try measured.stage.write(
                    #"{"measures": [{"platform": "\#(Fleet.Application.Compose.platformName)", "load": "benchmarks", "suite": "KitBenchmarks", "metric": "allocations", "reached": 1200}]}"#,
                    to: "comparison.json"
                )
                try measured.stage.tool("valgrind", #"case "$*" in */original/*) echo "==1== I   refs:      1,030" >&2 ;; */fork/*) echo "==1== I   refs:      1,050" >&2 ;; esac"#)
                _ = try await measured.eval()
                let lines = try await measured.eval().split(separator: "\n")
                #expect(lines.contains("worse than reached (×1.20): KitBenchmarks: 6 allocations, 4 in the original (×1.50)"))
                #expect(lines.contains("gap: KitBenchmarks: 6 allocations, 4 in the original (×1.50)"))
                #expect(lines.contains { $0.hasPrefix("not measured: GoneBenchmarks: in the original: ") })
                let last = lines.last ?? ""
                #if os(Linux)
                    let counts = 2
                #else
                    let counts = 1
                #endif
                #expect(last.hasPrefix("rule codes fork eval: rule-forks/a-m@"))
                #expect(last.contains(", under the original's own benchmarks: \(counts) counts of 1 benchmarks, 1 gaps, 1 worse than reached, 0 not steady, 1 not measured, in "))
                #expect(try measured.measures().subtracting(["KitBenchmarks instructions 1030 1050"]) == ["KitBenchmarks allocations 4 6", "KitBenchmarks cpu 5 5", "KitBenchmarks wall 7 7"])
                #expect(try measured.measures().count == counts + 2)
                let json = try JSON.parse(measured.stage.text("out.json"))
                #expect(Swift.String(json["baseline"]) == measured.baseline)
                #expect(Swift.String(json["load"]) == "benchmarks")
                #expect(try measured.stage.text("work/rule-forks-a-m/fork/m/Benchmarks/Package.swift").hasSuffix("package.platforms = [.macOS(\"27.0\")]\n"))
                #expect(try !measured.stage.exists("work/rule-forks-a-m/fork/m/Benchmarks/Package.resolved"))
            }

            @Test(.hang)
            func `package-benchmark's thresholds are read on both sides, and a benchmark without one in the fork is named`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.package], fork: [:])
                try measured.stage.write(
                    """
                    for word; do [ "$last" = --path ] && folder=$word; last=$word; done
                    count=4; [ "$side" = fork ] && count=3
                    echo "{\\"mallocCountTotal\\": $count, \\"instructions\\": 100}" > "$folder/Kit.a.p90.json"
                    echo no > "$folder/Kit.c.p90.json"
                    [ "$side" = fork ] || echo '{"mallocCountTotal": 1}' > "$folder/Kit.b.p90.json"

                    """,
                    to: "answers/benchmark"
                )
                let said = try await measured.eval()
                #expect(try measured.measures() == ["Kit.a allocations 4 3", "Kit.a instructions 100 100"])
                #expect(said.contains("not measured: Kit.b: in the fork: "))
                #expect(said.contains("the benchmark gave no measure\n"))
                #expect(!said.contains("gap: "))
                let ran = try measured.stage.calls.filter { $0.contains(" benchmark ") }
                #expect(ran.count == 2)
                #expect(ran.allSatisfy { $0.contains("--metric mallocCountTotal --metric instructions --metric cpuTotal --metric wallClock") })
                try measured.stage.write(
                    "for word; do [ \"$last\" = --path ] && folder=$word; last=$word; done\necho '{\"mallocCountTotal\": 1}' > \"$folder/Kit.d.p90.json\"\n",
                    to: "answers/benchmark"
                )
                #expect(try await !measured.eval().contains("not measured: "))
                #expect(try measured.measures() == ["Kit.d allocations 1 1"])
            }

            @Test(.hang)
            func `a package that stands on the fork is raised to the fork's macOS on both sides, in a copy`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.package], fork: [:])
                try measured.stage.write(
                    """
                    [ "$2" = resolve ] && for name in package-benchmark table; do
                        mkdir -p ".build/checkouts/$name"
                        [ "$name" = table ] && url=o/other || url=a/m
                        echo "let package = Package(name: \\"x\\", dependencies: [.package(url: \\"https://github.com/$url\\", from: \\"1.0.0\\")])" > ".build/checkouts/$name/Package.swift"
                    done
                    [ "$2" != edit ] || { mkdir -p "$5" && cp ".build/checkouts/$3/Package.swift" "$5/"; }

                    """,
                    to: "answers/package"
                )
                _ = try await measured.eval(exit: 2)
                for side in ["original", "fork"] {
                    let raised = "work/rule-forks-a-m/\(side)/m/Benchmarks/.build/raised"
                    #expect(try measured.stage.text("\(raised)/package-benchmark/Package.swift").hasSuffix(")\n\npackage.platforms = [.macOS(\"27.0\")]\n"))
                    #expect(try !measured.stage.exists("\(raised)/table/Package.swift"))
                }
            }

            @Test(.hang)
            func `the forks that the fork's manifest takes stand in the place of their originals in its benchmarks`() async throws {
                let taking = Measured.library.replacing(
                    #"name: "m", "#,
                    with: #"name: "m", dependencies: [.package(url: "https://github.com/rule-forks/dep", branch: "main")], "#
                )
                let measured = try await Measured(
                    original: [:],
                    fork: ["Package.swift": taking, "Benchmarks/Package.swift": Self.benchmarks()],
                    programs: ["KitBenchmarks": Measured.counting]
                )
                try measured.stage.write(
                    #"{"placement": [{"repository": "rule-forks/a-m", "class": "fork", "upstream": "file://\#(measured.stage.root)/upstream/m", "matches": "1.0.0", "baseline": "\#(measured.baseline)"}, {"repository": "rule-forks/dep", "class": "fork", "upstream": "https://github.com/o/dep"}]}"#,
                    to: "inventory.json"
                )
                _ = try await measured.eval()
                let mirrors = try measured.stage.text("work/rule-forks-a-m/fork/m/Benchmarks/.swiftpm/configuration/mirrors.json")
                #expect(mirrors.contains("o/dep"))
                #expect(mirrors.contains("rule-forks"))
            }

            @Test(.hang)
            func `a package that only the fork's checkouts hold is raised there alone, and a copy that is not made stops the load`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.package], fork: [:])
                let resolve = """
                    [ "$2" = resolve ] && case "$PWD/" in */fork/*)
                        mkdir -p .build/checkouts/package-benchmark
                        echo 'let package = Package(name: "x", dependencies: [.package(url: "https://github.com/a/m", from: "1.0.0")])' > .build/checkouts/package-benchmark/Package.swift ;;
                    esac

                    """
                try measured.stage.write(resolve + "[ \"$2\" != edit ] || { mkdir -p \"$5\" && cp \".build/checkouts/$3/Package.swift\" \"$5/\"; }\n", to: "answers/package")
                _ = try await measured.eval(exit: 2)
                #expect(try measured.stage.exists("work/rule-forks-a-m/fork/m/Benchmarks/.build/raised/package-benchmark/Package.swift"))
                #expect(try !measured.stage.exists("work/rule-forks-a-m/original/m/Benchmarks/.build/raised"))
                try measured.stage.write(resolve + "true\n", to: "answers/package")
                #expect(try await measured.eval(exit: 2).contains("swift package edit left no copy of package-benchmark"))
            }

            @Test(.hang)
            func `where no load gives a measure, each load's reason is said and the command ends with 2`() async throws {
                let measured = try await Measured(original: ["Package.swift": Self.package], fork: [:])
                let said = try await measured.eval(exit: 2)
                #expect(said.hasPrefix("rule codes fork eval: \(measured.stage.root)/checkout: not measured: "))
                #expect(said.contains("the fork's own load: the fork has no package in Benchmarks and no Tests/Same Input/main.swift"))
                #expect(said.contains("Benchmarks: "))
                #expect(said.contains("package-benchmark wrote no measure"))
                #expect(said.contains("the original's tests, a weak load: "))
                #expect(try !measured.stage.exists("out.json"))
            }

            @Test(.hang)
            func `benchmarks of the original that gave no measure are named by their folder, and their package is not the fork's own load`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.package], fork: [:])
                let said = try await measured.eval(exit: 2)
                #expect(said.contains("Benchmarks: package-benchmark wrote no measure"))
                #expect(said.contains("the fork's own load: the original has a package in Benchmarks too, and its benchmarks gave no measure"))
            }

            @Test(.hang)
            func `a package in the fork's Benchmarks that holds no benchmark gives no measure and no reason`() async throws {
                let measured = try await Measured(original: [:], fork: ["Benchmarks/Package.swift": Measured.library])
                #expect(try await measured.eval(exit: 2).contains("the fork's own load: it gave no measure and no reason"))
            }

            @Test
            func `packages of benchmarks are found in folders named for them, at most three deep`() throws {
                let stage = try Fleet.Application.Stage()
                for folder in ["", "Benchmarks/a/", "Benchmarks/a/b/", "Benchmarks/a/b/c/", "Benchmarks/.build/", "MyBenchmark/", "Other/"] {
                    try stage.write(Self.benchmarks(), to: "\(folder)Package.swift")
                }
                try stage.write(Measured.library, to: "Benchmarks/Package.swift")
                let folders = Eval.Sides.packages(of: stage.root)
                #expect(folders.first?.isEmpty == true)
                #expect(Swift.Set(folders) == ["", "Benchmarks", "Benchmarks/a", "Benchmarks/a/b", "MyBenchmark"])
                #expect(Swift.Set(Eval.Sides.folders(of: stage.root)) == ["", "Benchmarks/a", "Benchmarks/a/b", "MyBenchmark"])
            }

            static let tasks =
                Measured.program + """

                    if [ "$2" = --dry-run ]; then printf 'Box add\\nBox drop\\nstandard add\\n'; exit 0; fi
                    for word; do
                        case "$last" in --iterations) passes=$word ;; --tasks) task=$word ;; replace-all) record=$word ;; esac
                        last=$word
                    done
                    [ "$task $side" = "Box drop fork" ] && exit 3
                    echo "{\\"allocations\\": $((10 + passes * each)), \\"cpu\\": 5, \\"wall\\": 7}" >> "${RULE_FORK_EVAL:-/dev/null}"
                    [ "$record" = "${record%/none}" ] && echo "{\\"tasks\\": [{\\"title\\": \\"$task\\", \\"results\\": {\\"1024\\": [[0, ${each}000000000]]}}]}" > "$record"
                    exit 0

                    """

            static let valgrind = """
                [ "$1" = --version ] && exit 0
                for word; do
                    [ "$last" = --iterations ] && passes=$word
                    case "$word" in */original/*) each=30 ;; */fork/*) each=50 ;; esac
                    last=$word
                done
                [ -n "$passes" ] && echo "==1== I   refs:      $((1000 + passes * each))" >&2
                exit 0
                """

            @Test(.hang)
            func `a collections benchmark is counted for each pass, and its instructions only where its time is worse`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.collections], fork: [:], programs: ["KitBenchmarks": Self.tasks])
                try measured.stage.tool("valgrind", Self.valgrind)
                let said = try await measured.eval()
                #if os(Linux)
                    #expect(try measured.measures() == ["Box add allocations 4 6", "Box add wall 4 6", "Box add instructions 30 50"])
                #endif
                #expect(said.contains("gap: Box add: 6 allocations, 4 in the original (×1.50)"))
                #expect(said.contains("not measured: Box drop: in the fork: "))
                #expect(said.contains("not measured: GoneBenchmarks: "))
                #expect(!said.contains("standard add"))
                let unrecorded = Self.tasks.replacing(#"[ "$record" = "${record%/none}" ]"#, with: "false")
                try measured.stage.write(unrecorded, to: "programs/KitBenchmarks")
                _ = try await measured.eval()
                #expect(try measured.measures() == ["Box add allocations 4 6"])
            }

            @Test(.hang)
            func `without valgrind no instructions are counted`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.collections], fork: [:], programs: ["KitBenchmarks": Self.tasks])
                try measured.stage.tool("valgrind", "exit 1")
                _ = try await measured.eval()
                #expect(try measured.measures() == ["Box add allocations 4 6", "Box add wall 4 6"])
            }

            @Test(.hang)
            func `a program that valgrind cannot run on one side has no instructions`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.collections], fork: [:], programs: ["KitBenchmarks": Self.tasks])
                try measured.stage.tool("valgrind", "case \"$*\" in */fork/*) exit 0 ;; esac\n\(Self.valgrind)")
                _ = try await measured.eval()
                #expect(try measured.measures() == ["Box add allocations 4 6", "Box add wall 4 6"])
            }

            @Test(.hang)
            func `a package of benchmarks that only the fork holds runs against the original too`() async throws {
                let measured = try await Measured(original: [:], fork: ["Benchmarks/Package.swift": Self.benchmarks()], programs: ["KitBenchmarks": Measured.counting])
                let said = try await measured.eval()
                #expect(said.contains(", under the fork's own load: "))
                #expect(try measured.measures().contains("KitBenchmarks allocations 4 6"))
            }

            static let same =
                Measured.program + """

                    if [ "$1" = --names ]; then printf 'operation\\tadd\\noperation\\tdrop\\n'; exit 0; fi
                    for word; do
                        case "$last" in --measure) operation=$word ;; --count) count=$word ;; --cases) cases=$word ;; esac
                        last=$word
                    done
                    if [ -z "$count" ]; then
                        [ "$operation $side" = "drop fork" ] && exit 3
                        [ "$cases" = "$(cat "${0%/work/*}/alike")" ] || exit 4
                        n=10; [ -n "$operation" ] && n=$((10 + each))
                        echo "{\\"allocations\\": $n, \\"cpu\\": 5, \\"wall\\": 7}" >> "${RULE_FORK_EVAL:-/dev/null}"
                        exit 0
                    fi
                    [ "$count" = 300 ] || exit 5
                    printf '0\\tgives\\ta\\t\\n0\\tgives\\tb\\t\\n'
                    printf "1\\tgives\\t$(cat "${0%/work/*}/differing-$side")\\t\\n1\\tgives\\tb\\t\\n"
                    printf '2\\tends\\t\\t139\\n2\\tgives\\tb\\t\\nend\\n'

                    """

            private static func input(_ differing: Swift.String = "y") async throws -> Measured {
                let measured = try await Measured(
                    original: [:],
                    fork: ["Tests/Same Input/main.swift": "print(1)\n"],
                    programs: ["Same": Self.same]
                )
                try measured.stage.write("0", to: "alike")
                try measured.stage.write("x", to: "differing-original")
                try measured.stage.write(differing, to: "differing-fork")
                return measured
            }

            @Test(.hang)
            func `each operation of the fork's input program is counted by itself over the inputs both sides answer alike`() async throws {
                let measured = try await Self.input()
                let said = try await measured.eval()
                #expect(try measured.measures().contains("add allocations 4 6"))
                #expect(said.contains("not measured: drop: in the fork: "))
                #expect(said.contains(", under the fork's own load: "))
            }

            @Test(.hang)
            func `an input program whose sides answer no input alike measures nothing`() async throws {
                let measured = try await Self.input()
                try measured.stage.write(Self.same.replacing(#"0\tgives\ta\t\n"#, with: #"0\tends\t\t1\n"#), to: "programs/Same")
                #expect(try await measured.eval(exit: 2).contains("the two sides answer no input alike"))
            }

            static let suite =
                Measured.program + """

                    last=; for word; do case "$last" in --filter) filter=$word ;; esac; last=$word; done
                    case "$*" in M_Tests.RuleForkEvalNothing) n=1000 ;; *RuleForkEvalNothing*) n=10 ;; *) n=$((10 + each)) ;; esac
                    echo "{\\"allocations\\": $n, \\"cpu\\": 9, \\"wall\\": 9}" >> "$RULE_FORK_EVAL"
                    case "$*" in *Broken*) exit 3 ;; esac
                    exit 0

                    """

            private static func tests(listing: Swift.String = "printf 'M_Tests.Kit/a()\\nM_Tests.Broken/b()\\nM_Tests.Old/testA\\n'\n") async throws -> Measured {
                let files = ["Package.swift": Measured.tested, "Tests/M Tests/A.swift": "import Testing\n"]
                let measured = try await Measured(
                    original: files.merging(["Package.resolved": #"{"pins": [], "version": 3}"#], uniquingKeysWith: { $1 }),
                    fork: files,
                    programs: ["M Tests-test-runner": Self.suite]
                )
                try measured.stage.write(listing, to: "answers/list")
                return measured
            }

            @Test(.hang)
            func `each suite of the original's tests is a process of its own, less what a run of nothing costs`() async throws {
                let measured = try await Self.tests()
                let said = try await measured.eval()
                #expect(said.contains(", under the original's tests, a weak load: "))
                #expect(try measured.measures().contains("M_Tests.Kit allocations 4 6"))
                #expect(try measured.measures().contains("M_Tests.Old allocations 4 6"))
                #expect(said.contains("not measured: M_Tests.Broken: in the original: "))
            }

            @Test(.hang)
            func `a test file that does not compile in the fork is set aside on both sides`() async throws {
                let files = ["Package.swift": Measured.tested.replacing("Tests/M Tests", with: "Tests"), "Tests/A.swift": "import Testing\n"]
                let measured = try await Measured(original: files, fork: files, programs: ["M Tests-test-runner": Self.suite])
                try measured.stage.write("echo 'M_Tests.Kit/a()'\n", to: "answers/list")
                try measured.stage.write(
                    """
                    file="$PWD/Tests/A.swift"
                    if [ "$side" = original ]; then if [ -e "$file" ]; then touch "$TMPDIR/kept"; fi
                    elif [ -e "$file" ]; then echo "$file:1:1: error: no such type"; exit 1; fi

                    """,
                    to: "answers/tests"
                )
                let said = try await measured.eval()
                #expect(said.contains("build 1: 1 errors, 1 test files set aside"))
                #expect(try !measured.stage.exists("kept"))
                #expect(try measured.measures().contains("M_Tests.Kit allocations 4 6"))
            }

            @Test(.hang)
            func `an original without pins that does not build is not built again`() async throws {
                let files = ["Package.swift": Measured.tested, "Tests/M Tests/A.swift": "import Testing\n"]
                let measured = try await Measured(original: files, fork: files)
                try measured.stage.write("if [ \"$side\" = original ]; then echo 'error: no'; exit 1; fi\n", to: "answers/tests")
                let said = try await measured.eval(exit: 2)
                #expect(said.contains("failed outside the upstream's tests: error: no"))
                #expect(!said.contains("Package.resolved"))
            }

            @Test(.hang)
            func `an original that does not build with the versions it pins is built once more without them`() async throws {
                let measured = try await Self.tests()
                try measured.stage.write(
                    """
                    file="$PWD/Tests/M Tests/A.swift"
                    if [ "$side" = original ]; then
                        if [ -e Package.resolved ] && [ -e "$file" ]; then echo "$file:1:1: error: no such type"; exit 1; fi
                        if [ -e Package.resolved ]; then echo 'error: no such version'; exit 1; fi
                        if [ ! -e "$file" ]; then echo 'error: the test is gone'; exit 1; fi
                    fi

                    """,
                    to: "answers/tests"
                )
                let said = try await measured.eval()
                #expect(said.contains("the original does not build with the versions its Package.resolved pins ("))
                #expect(try measured.measures().contains("M_Tests.Kit allocations 4 6"))
                try measured.stage.write("if [ \"$side\" = original ]; then echo 'error: no'; exit 1; fi\n", to: "answers/tests")
                #expect(try await measured.eval(exit: 2).contains("failed outside the upstream's tests: error: no"))
            }

            @Test(.hang)
            func `sides that share no suite, and suites whose runs leave no counts, are said`() async throws {
                let apart = try await Self.tests(listing: "[ \"$side\" = fork ] || echo 'M_Tests.Kit/a()'\n")
                #expect(try await apart.eval(exit: 2).contains("the two sides share no test suite"))
                let silent = try await Self.tests()
                try silent.stage.write("#!/bin/sh\nexit 0\n", to: "programs/M Tests-test-runner")
                #expect(try await silent.eval(exit: 2).contains("a run of no test left no counts"))
            }

            @Test(.hang)
            func `a fork without a baseline, a counter that does not compile and a build that names no folder are refused by name`() async throws {
                let measured = try await Measured(original: ["Benchmarks/Package.swift": Self.benchmarks()], fork: [:], programs: ["KitBenchmarks": Measured.counting])
                try measured.state(baseline: nil)
                #expect(
                    try await measured.eval(exit: 2)
                        .contains("rule.codes' inventory states no baseline of rule-forks/a-m at 1.0.0, the version it matches")
                )
                try measured.state(baseline: measured.baseline)
                #expect(try await measured.eval("--revision", "gone", exit: 2).contains("checkout --quiet gone -- failed: "))
                #expect(try await measured.eval("--minutes", "0", exit: 2).contains("the counter does not compile: "))
                for minutes in [Swift.Int.max, .min] {
                    #expect(try await measured.eval("--minutes=\(minutes)", exit: 2).contains("--minutes \(minutes) is longer than a clock counts"))
                }
                try measured.stage.write("", to: "answers/pathless")
                #expect(try await measured.eval(exit: 2).contains("swift build names no folder of products"))
                try measured.stage.tool("git", "case \"$*\" in */work/*'rev-parse HEAD'*) echo none; exit 0 ;; esac\nPATH=${PATH#*:}; export PATH; exec git \"$@\"")
                #expect(try await measured.eval(exit: 2).contains("none is not a commit"))
                try measured.stage.tool("git", "PATH=${PATH#*:}; export PATH; exec git \"$@\"")
                try measured.stage.tool("clang", "echo 'no such header' >&2; exit 1")
                #expect(try await measured.eval(exit: 2).contains("the counter does not compile: no such header"))
            }

            @Test(.hang)
            func `the commit asked for is measured, and a comparison that cannot be read stops nothing`() async throws {
                let measured = try await Measured(original: ["Package.swift": Self.benchmarks()], fork: [:], programs: ["KitBenchmarks": Measured.counting])
                let first = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(measured.stage.root)/checkout", "rev-parse", "HEAD"]).out.filter { !$0.isWhitespace }
                let more = ["-c", "core.hooksPath=/dev/null", "-c", "user.name=a", "-c", "user.email=a@example.com", "commit", "--quiet", "--allow-empty", "--message", "2"]
                let made = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(measured.stage.root)/checkout"] + more)
                #expect(made.code == 0, "\(made.err)")
                try measured.stage.write("no JSON", to: "comparison.json")
                let options = ["--inventory", "../inventory.json", "--comparison", "../comparison.json", "--work", "../work", "--revision", first]
                let said = try await measured.stage.run(["fork", "eval"] + options, in: "checkout").out
                #expect(said.contains("; no count is compared with one that was reached\n"))
                #expect(said.contains("rule codes fork eval: rule-forks/a-m@\(first.prefix(12)) beside "))
            }
        #endif
    }
#endif
