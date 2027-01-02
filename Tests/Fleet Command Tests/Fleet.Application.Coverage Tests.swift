#if Command
    import Fleet_Command_Test_Support
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang)
    struct `Fleet.Application.Coverage Tests` {
        @Test
        func `coverage counts a library function under a trait of the package`() {
            let manifest = """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    traits: [.trait(name: "SomeTrait")],
                    targets: [.target(name: "Kit")]
                )
                """
            let source = """
                #if SomeTrait
                public func linked() -> Int { 1 }
                #endif
                """
            let traits = Swift.Set(Fleet::Fleet.Counted.Manifest(manifest).traits)
            #expect(traits == ["SomeTrait"])
            let declarations = Source::Source.Swift.declarations(in: source, traits: traits)
            #expect(declarations.map(\.spelled) == ["linked()"])
            #expect(declarations.map(\.condition) == ["(true)"])
            #expect(Benchmark.Suite.Platform.absent(declarations, decided: ["(true)": true]).isEmpty)
        }

        @Test
        func `coverage runs the tests of the package under Tests beside the package's own`() {
            let both = Fleet.Application.Coverage.suites(manifest: ".testTarget(", nested: true, build: "/b")
            #expect(both.map(\.package) == [".", "Tests"])
            #expect(both.first?.arguments == ["--scratch-path", "/b"])
            #expect(both.last?.arguments == ["--package-path", "Tests", "--scratch-path", "/b/tests"])
            #expect(Fleet.Application.Coverage.suites(manifest: ".target(", nested: true, build: "/b").map(\.package) == ["Tests"])
            #expect(Fleet.Application.Coverage.suites(manifest: ".target(", nested: false, build: "/b").map(\.package) == ["."])
        }

        #if os(Linux)
            static let swift = """
                name=own
                case "$*" in *"--package-path Tests"*) name=tests ;; esac
                case "$*" in
                  *-print-target-info*) echo "  \\"runtimeResourcePath\\": \\"$COVERAGE/../lib/swift\\",";;
                  *--show-bin-path*) echo 'Building'; echo "$COVERAGE/bin-$name";;
                  build*) if [ -e "$COVERAGE/unbuilt" ]; then cat "$COVERAGE/log"; exit 1; fi;;
                  *dump-package*) cat "$COVERAGE/dump";;
                  test*)
                    if [ -e "$COVERAGE/export-$name" ]; then mkdir -p "${LLVM_PROFILE_FILE%/*}"; : > "$LLVM_PROFILE_FILE"; fi
                    cat "$COVERAGE/log"; exit "$(cat "$COVERAGE/code")";;
                  *demangle*--expand*) ;;
                  *demangle*) shift 2; for each; do echo "$each ---> ${each#\\$s}()"; done;;
                esac
                """

            static let export = """
                case "$*" in *raw-tests*) cat "$COVERAGE/export-tests" ;; *) cat "$COVERAGE/export-own" ;; esac
                """

            static func toolchain(_ stage: Fleet.Application.Stage) throws {
                try stage.tool("llvm-profdata", "exit 0")
                try stage.tool("llvm-cov", Self.export)
                try stage.write("", to: "lib/swift/empty")
                for name in ["own", "tests"] {
                    try stage.write("", to: "answers/bin-\(name)/Kit Tests-test-runner")
                    try stage.write("", to: "answers/bin-\(name)/Kit Tests.so")
                }
            }

            static let compiler = """
                for last; do :; done
                sed -n 's/^#warning("\\(.*false.*\\)")$/\\1/p' "$last" | while read -r line; do printf "%b\\n" "$line"; done
                """

            private static func stage(
                source: Swift.String = "public func used() -> Int { 1 }\npublic func unused() -> Int { 2 }\n",
                functions: [(name: Swift.String, line: Swift.Int, count: Swift.Int)]? = [("used", 1, 3), ("unused", 2, 0)],
                nested: Swift.Bool = false
            ) throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", Self.swift)
                try stage.tool("swiftc", Self.compiler)
                try stage.tool("clang", "exit 0")
                try Self.toolchain(stage)
                try stage.write(
                    #"let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests")])"#,
                    to: "kit/Package.swift"
                )
                try stage.write(source, to: "kit/Sources/Kit/Kit.swift")
                try stage.write(
                    #"{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [], "targets": [{"name": "Kit", "type": "regular", "dependencies": [], "exclude": [], "settings": []}]}"#,
                    to: "answers/dump"
                )
                try stage.write("", to: "answers/log")
                try stage.write("0", to: "answers/code")
                if let functions { try stage.write(Self.export(functions, at: stage.root), to: "answers/export-own") }
                if nested { try stage.write("let package = Package(name: \"tests\")", to: "kit/Tests/Package.swift") }
                return stage
            }

            private static func export(_ functions: [(name: Swift.String, line: Swift.Int, count: Swift.Int)], at root: Swift.String) -> Swift.String {
                let file = "\(root)/kit/Sources/Kit/Kit.swift"
                let written = functions.map { #"{"name": "$s\#($0.name)", "count": \#($0.count), "filenames": ["\#(file)"], "regions": [[\#($0.line), 29, \#($0.line), 47, 0]]}"# }
                let covered = functions.count { $0.count > 0 }
                return
                    #"{"data": [{"files": [{"filename": "\#(file)", "summary": {"lines": {"count": \#(functions.count), "covered": \#(covered)}}}], "functions": [\#(written.joined(separator: ", "))]}]}"#
            }

            private static func run(
                _ stage: Fleet.Application.Stage,
                _ options: Swift.String...,
                exit code: Swift.Int32
            ) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["coverage"] + options, exit: code, in: "kit", environment: ["COVERAGE": "\(stage.root)/answers"])
            }

            @Test
            func `a target that is no library target is named as not measured`() async throws {
                let stage = try Self.stage(functions: [("used", 1, 3), ("unused", 2, 1)])
                let target = #""type": "macro", "dependencies": [], "exclude": [], "settings": []"#
                try stage.write(
                    #"{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [], "targets": [{"name": "Kit Macro", \#(target)}, {"name": "Kit", \#(target)}]}"#,
                    to: "answers/dump"
                )
                let ended = try await Self.run(stage, "--json", exit: 0)
                #expect(ended.err == "rule codes coverage: Kit Macro is not measured: it is no library target\n")
                #expect(ended.out.contains(#""targets not measured":["Kit Macro"]"#))
            }

            @Test
            func `a library target that no product holds is judged`() async throws {
                let stage = try Self.stage(source: "public func used() -> Int { 1 }\n", functions: [("used", 1, 1)], nested: true)
                let target = #""type": "regular", "dependencies": [], "exclude": [], "settings": []"#
                try stage.write(
                    #"{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [], "targets": [{"name": "Core", \#(target)}, {"name": "Kit", \#(target)}]}"#,
                    to: "answers/dump"
                )
                try stage.write("public func alone() -> Int { 1 }\n", to: "kit/Sources/Core/Core.swift")
                let export = Self.export([("alone", 1, 0)], at: stage.root).replacing("Kit/Kit.swift", with: "Core/Core.swift")
                try stage.write(export, to: "answers/export-tests")
                let ended = try await Self.run(stage, exit: 1)
                #expect(ended.out.contains("Core: 0 of 1 functions executed, "))
                #expect(ended.out.contains("never executed\talone()\tSources/Core/Core.swift:1\n"))
                #expect(ended.err.isEmpty)
                #expect(try stage.calls.contains { $0.hasPrefix("llvm-cov export ") && $0.hasSuffix("/kit/Sources/Core \(stage.root)/kit/Sources/Kit") })
            }

            @Test
            func `a function that no test ran makes the package red, and is named with its place`() async throws {
                let stage = try Self.stage()
                let ended = try await Self.run(stage, exit: 1)
                #expect(
                    ended.out == """
                        Kit: 1 of 2 functions executed, 1 of 2 lines; 0 public declarations not on this platform; 0 generated functions not judged, 0 exceptions
                            never executed\tunused()\tSources/Kit/Kit.swift:2
                        red: 1 of 2 functions never executed; 1 of 2 lines

                        """
                )
                #expect(ended.err.isEmpty)
                let calls = try stage.calls
                #expect(
                    calls.contains {
                        $0.hasPrefix("swift build --scratch-path ")
                            && $0.contains(" --enable-all-traits --build-tests --enable-code-coverage -Xswiftc -Xllvm -Xswiftc -instrprof-atomic-counter-update-all ")
                    }
                )
                #expect(calls.contains { $0.hasPrefix("swift build --scratch-path ") && $0.hasSuffix("/coverage/trap.o -Xlinker --wrap=_exit -Xlinker --wrap=_Exit") })
                #expect(
                    calls.contains {
                        $0.hasPrefix("swift test --skip-build --scratch-path ")
                            && $0.contains(" --enable-all-traits --experimental-maximum-parallelization-width \(Fleet.Application.Test.width) --event-stream-version ")
                    }
                )
                #expect(
                    calls.contains {
                        $0.hasPrefix("llvm-cov export ") && $0.hasSuffix(" -object \(stage.root)/answers/bin-own/Kit Tests.so -sources \(stage.root)/kit/Sources/Kit")
                    }
                )
            }

            @Test
            func `a package whose every function ran is green, also what only the package of tests ran`() async throws {
                let stage = try Self.stage(nested: true)
                try stage.write(Self.export([("used", 1, 0), ("unused", 2, 1)], at: stage.root), to: "answers/export-tests")
                let ended = try await Self.run(stage, "--build", "\(stage.root)/build", exit: 0)
                #expect(ended.out.hasSuffix("\ngreen: 2 functions, every one executed; 1 of 2 lines; 0 exceptions; 0 public declarations are not on this platform\n"))
                #expect(try stage.exists("build/coverage/trap.c"))
            }

            @Test
            func `JSON holds one object for each function, exception and absent declaration, and the package last`() async throws {
                let source = """
                    public func used() -> Int { 1 }
                    public func stop() -> Never { while true {} }
                    #if os(macOS)
                    public func apple() -> Int { 1 }
                    #endif

                    """
                let stage = try Self.stage(source: source, functions: [("used", 1, 3), ("stop", 2, 0)])
                let ended = try await Self.run(stage, "--json", exit: 0)
                #expect(
                    ended.out == """
                        {"target":"Kit","function":"used()","file":"Sources/Kit/Kit.swift","line":1,"count":3,"state":"executed"}
                        {"target":"Kit","function":"stop()","file":"Sources/Kit/Kit.swift","line":2,"reason":"returns Never, or is written inside what does","state":"exception"}
                        {"target":"Kit","declaration":"apple()","state":"absent"}
                        {"package":"kit","state":"green","functions":1,"executed":1,"never executed":0,"absent":1,"exceptions":1,"lines":2,"lines executed":1,"tests passed":true,"targets not measured":[]}

                        """
                )
                let shown = try await Self.run(stage, exit: 0)
                #expect(shown.out.contains("\n    exception\tstop()\tSources/Kit/Kit.swift:2\treturns Never, or is written inside what does\n    absent\tapple()\n"))
            }

            @Test
            func `a fork is tested with its default traits, and a name that cannot be demangled is shown as it is`() async throws {
                let stage = try Self.stage()
                try stage.tool("swift", Self.swift.replacing("*demangle*)", with: "*demangle*) exit 1;; none)"))
                let made = try await Fleet.Application.Sweep.Lint.run(
                    ["sh", "-c", "cd \"$1\" && git init -q && git remote add origin https://github.com/rule-forks/a-kit", "sh", "\(stage.root)/kit"]
                )
                #expect(made.code == 0, "\(made.err)")
                let ended = try await Self.run(stage, "--json", exit: 1)
                #expect(ended.out.contains(#"{"target":"Kit","function":"$sunused","file":"Sources/Kit/Kit.swift","line":2,"count":0,"state":"never executed"}"#))
                #expect(try !stage.calls.contains { $0.contains("--enable-all-traits") })
            }

            @Test
            func `what ran before is read again without a run, and tests that name no record give none`() async throws {
                let stage = try Self.stage()
                try stage.tool("swift", "exit 0")
                let folder = "\(stage.root)/kit"
                let none = try await Fleet.Application.Coverage.exports(manifest: "testTarget", root: folder, build: ".build", running: false)
                #expect(none.exports.isEmpty)
                #expect(none.failed == 0)
                let ran = try await Fleet.Application.Coverage.exports(manifest: "testTarget", root: folder, build: ".build")
                #expect(ran.exports.isEmpty)
            }

            @Test
            func `failing tests make a covered package red, and their lines are shown`() async throws {
                let stage = try Self.stage(functions: [("used", 1, 1), ("unused", 2, 1)])
                try stage.write("1", to: "answers/code")
                try stage.write("compiled\n✘ Test used() recorded an issue at Kit.swift:1:1\n", to: "answers/log")
                let ended = try await Self.run(stage, exit: 1)
                #expect(ended.out.hasSuffix("red: 0 of 2 functions never executed; 2 of 2 lines; the tests failed\n"))
                #expect(ended.err.hasPrefix("the tests failed (swift test ended with 1)\n"))
                #expect(ended.err.contains("✘ Test used() recorded an issue"))
            }

            @Test
            func `tests that were killed are said to be, with a record and without one`() async throws {
                let recorded = try Self.stage(functions: [("used", 1, 1), ("unused", 2, 1)])
                try recorded.write("137", to: "answers/code")
                let ended = try await Self.run(recorded, exit: 1)
                #expect(ended.err.contains("signal 9"))
                #expect(!ended.err.contains("the tests failed"))
                #expect(!ended.err.contains("swift test ended with"))
                let unrecorded = try Self.stage(functions: nil)
                try unrecorded.write("137", to: "answers/code")
                #expect(try await Self.run(unrecorded, exit: 1).err.contains("the tests gave no coverage record (the"))
            }

            @Test
            func `a build that names no folder for its programs gives no record`() async throws {
                let stage = try Self.stage()
                try stage.tool("swift", Self.swift.replacing(#"echo 'Building'; echo "$COVERAGE/bin-$name""#, with: ":"))
                let ended = try await Self.run(stage, exit: 1)
                #expect(ended.out.contains("0 of 0 functions never executed"), "\(ended.out)")
                #expect(ended.out.contains("nothing measured in Kit"), "\(ended.out)")
            }

            @Test
            func `what llvm-cov says is shown where it gives no record`() async throws {
                let stage = try Self.stage()
                try stage.tool("llvm-cov", "echo 'no such format' >&2; exit 1")
                let ended = try await Self.run(stage, exit: 1)
                #expect(ended.err.contains("llvm-cov gave no record: no such format"))
            }

            @Test
            func `counters too large to merge are capped, and the record is read again`() async throws {
                let stage = try Self.stage()
                try stage.tool(
                    "llvm-profdata",
                    #"if [ ! -e "$COVERAGE/capped" ]; then : > "$COVERAGE/capped"; echo "warning: $3: excessively large counter value suggests corrupted profile data" >&2; fi"#
                )
                let ended = try await Self.run(stage, exit: 1)
                #expect(ended.out.contains("1 of 2 functions never executed"), "\(ended.out)")
                #expect(try stage.text("answers/capped").isEmpty)
            }

            @Test
            func `a profile without counters is left as it is, and one that cannot be read is named`() throws {
                let folder = "/tmp/rule-coverage-cap-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(folder) }
                try Fleet.Application.Allocations.create(folder)
                try Fleet.Application.Compose.write("no profile", at: "\(folder)/a.profraw")
                try Fleet.Application.Coverage.cap(["\(folder)/a.profraw"])
                #expect(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(folder)/a.profraw")) == "no profile")
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Coverage.cap(["\(folder)/gone.profraw"]) }
            }

            @Test
            func `a target in no product leaves out the files that its manifest excludes`() async throws {
                let stage = try Self.stage()
                try stage.write(
                    #"{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [], "targets": [{"name": "Kit", "type": "regular", "dependencies": [], "exclude": [], "settings": []}, {"name": "Held", "type": "regular", "dependencies": [], "exclude": ["Skipped.swift"], "settings": []}]}"#,
                    to: "answers/dump"
                )
                try stage.write("public func skipped() {}\n", to: "kit/Sources/Held/Skipped.swift")
                let ended = try await Self.run(stage, exit: 1)
                #expect(ended.out.contains("1 of 2 functions never executed"), "\(ended.out)")
            }

            @Test
            func `the programs of a build are the test bundles and runners, in either layout`() throws {
                let folder = "/tmp/rule-coverage-binaries-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(folder) }
                for made in ["Flat.xctest", "Deep.xctest"] { try Fleet.Application.Allocations.create(made == "Flat.xctest" ? folder : "\(folder)/\(made)/Contents/MacOS") }
                for file in ["Flat.xctest", "Deep.xctest/Contents/MacOS/Deep", "Kit-test-runner", "Kit.so", "other"] {
                    try Fleet.Application.Compose.write("", at: "\(folder)/\(file)")
                }
                #expect(try Fleet.Application.Coverage.binaries(in: folder) == ["\(folder)/Deep.xctest/Contents/MacOS/Deep", "\(folder)/Flat.xctest", "\(folder)/Kit.so"])
                #expect(try Fleet.Application.Coverage.binaries(in: "").isEmpty)
                #expect(try Fleet.Application.Coverage.binaries(in: "\(folder)/gone").isEmpty)
            }

            @Test
            func `without a record the package is red, and not built when what it depends on does not compile`() async throws {
                let stage = try Self.stage(functions: nil)
                try stage.write("1", to: "answers/code")
                try stage.write(Self.export([("used", 1, 1)], at: stage.root), to: "kit/.build/coverage/record-own.json")
                try stage.write((1...30).map { "line \($0)\n" }.joined(), to: "answers/log")
                let red = try await Self.run(stage, exit: 1)
                #expect(red.out.hasSuffix("red: 0 of 0 functions never executed; 0 of 0 lines; nothing measured in Kit; the tests failed\n"))
                #expect(red.err.hasPrefix("the tests gave no coverage record (swift test ended with 1)\n"))
                #expect(red.err.contains("line 30\n"))
                let counted = try await Self.run(stage, "--json", exit: 1)
                #expect(
                    counted.out
                        == #"{"package":"kit","state":"red","functions":0,"executed":0,"never executed":0,"absent":0,"exceptions":0,"lines":0,"lines executed":0,"tests passed":false,"targets not measured":[]}"#
                        + "\n"
                )
                #expect(!red.err.contains("line 5\n"))
                try stage.write("/b/.build/checkouts/json/Sources/JSON/JSON.swift:1:1: error: no such module\n", to: "answers/log")
                try stage.write("", to: "answers/unbuilt")
                let broken = try await Self.run(stage, exit: 1)
                #expect(broken.out.hasSuffix("notbuilt: kit depends on json, which does not compile\n"))
                #expect(broken.err.hasPrefix("it depends on json, which does not compile\n"))
            }

            @Test
            func `an error the compiler coloured is shown, and not only the last lines`() {
                let red = "\u{1B}[1;31m"
                let plain = "\u{1B}[0;0m"
                let progress = (1...30).map { "[\($0) / 30] Kit" }.joined(separator: "\n")
                let shown = Fleet.Application.Coverage.failures("/kit/Tests/T.swift:2:8: \(red)error: \(plain)no 'X'\n\(progress)")
                #expect(shown.first == "/kit/Tests/T.swift:2:8: error: no 'X'")
            }

            @Test
            func `a package that declares no function is empty, and a generated one is not judged`() async throws {
                let stage = try Self.stage(source: "public struct Kit {}\n", functions: nil)
                let ended = try await Self.run(stage, exit: 0)
                #expect(ended.out.hasSuffix("empty: kit declares no function\n"))
                try stage.write("public func made() {}\n", to: "kit/Sources/Kit/Generated/Made.swift")
                try stage.write(Self.export([("made", 1, 0)], at: stage.root).replacing("Kit/Kit.swift", with: "Kit/Generated/Made.swift"), to: "answers/export-own")
                let made = try await Self.run(stage, exit: 0)
                #expect(made.out.contains("Kit: 0 of 0 functions executed, 0 of 0 lines; 0 public declarations not on this platform; 1 generated functions not judged, 0 exceptions\n"))
            }

            @Test
            func `C source that the manifest excludes and a shim includes is read and not judged, and the shim is`() async throws {
                let stage = try Self.stage(nested: true)
                let manifest =
                    #"let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Over", dependencies: [.target(name: "Kit")]), .target(name: "Kit", exclude: ["./others/", "Notes.swift"]), .testTarget(name: "Kit Tests")])"#
                try stage.write(manifest, to: "kit/Package.swift")
                func export(_ file: Swift.String, _ name: Swift.String, _ count: Swift.Int) -> Swift.String {
                    Self.export([(name, 1, count)], at: stage.root).replacing("Kit/Kit.swift", with: "Kit/\(file)")
                }
                try stage.write(export("others/big.c", "big", 0), to: "answers/export-own")
                try stage.write(export("shim.c", "shim", 1), to: "answers/export-tests")
                let ended = try await Self.run(stage, exit: 0)
                #expect(ended.out.contains("Kit: 1 of 1 functions executed, 1 of 1 lines; "))
                #expect(ended.out.contains("; 0 generated functions not judged, 1 vendored functions not judged, 0 exceptions\n"))
                #expect(ended.out.contains("green: 1 functions, every one executed; 1 of 1 lines"))
                let listed = try await Self.run(stage, "--json", exit: 0)
                #expect(listed.out.contains(#"{"target":"Kit","function":"big()","file":"Sources/Kit/others/big.c","line":1,"count":0,"state":"never executed"}"#))
                try stage.write(export("shim.c", "shim", 0), to: "answers/export-tests")
                #expect(try await Self.run(stage, exit: 1).out.contains("never executed\tshim()\tSources/Kit/shim.c:1\n"))
            }

            @Test
            func `what coverage cannot do without ends with 2 and is named`() async throws {
                let stage = try Self.stage()
                try stage.tool("clang", "echo 'no clang' >&2; exit 1")
                let bare = try await Self.run(stage, exit: 1)
                #expect(bare.err == "no handler for traps, so what only an exit test runs reads as never executed: no clang\n\n")
                #expect(try !stage.calls.contains { $0.contains("-Xlinker") })
                try stage.write("{", to: "answers/export-own")
                let torn = try await Self.run(stage, exit: 2)
                #expect(torn.err.contains("cannot read the coverage export \(stage.root)/kit/.build/coverage/record-own.json: "))
                try stage.write("public func used() {}\n#if os(macOS)\npublic func apple() {}\n#endif\n", to: "kit/Sources/Kit/Kit.swift")
                try stage.tool("swiftc", "echo 'no compiler' >&2; exit 1")
                let undecided = try await Self.run(stage, exit: 2)
                #expect(undecided.err.contains("swiftc -typecheck did not decide the platform conditions: no compiler"))
                try stage.write("let package = 1\n", to: "kit/Package.swift")
                let nameless = try await Self.run(stage, exit: 2)
                #expect(nameless.err.contains("Package.swift names no package"))
            }

            @Test
            func `many names are demangled two hundred at a time, each once`() async throws {
                let mangled = (0..<401).map { "$sSi\($0)" }
                let output = try await Fleet.Application.Coverage.demangled(mangled, [])
                for name in [mangled[0], mangled[199], mangled[200], mangled[400]] {
                    #expect(output.split(separator: "\n").count { $0 == name || $0.hasPrefix("\(name) ") } == 1, "\(name)")
                }
                #expect(try await Fleet.Application.Coverage.demangled([], []).isEmpty)
            }
        #endif
    }
#endif
