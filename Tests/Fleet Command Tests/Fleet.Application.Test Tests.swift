#if Command
    import Fleet_Command_Test_Support
    import Command
    import Kernel
    import Process
    import Process_Current
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Test Tests` {
        @Test func `a package with a test target is built once and then tested, one without is built, and the tests package is tested`() {
            let tested = Fleet.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: true, width: 8)
            #expect(tested.map(\.directory) == [".", ".", ".", "Tests", "Tests"])
            #expect(
                tested.map(\.arguments) == [
                    ["--version"],
                    Fleet.Application.Test.Limits.build,
                    ["test", "-c", "release", "--enable-all-traits", "--skip-build", "--experimental-maximum-parallelization-width", "8"],
                    Fleet.Application.Test.Limits.build,
                    ["test", "-c", "release", "--enable-all-traits", "--skip-build", "--experimental-maximum-parallelization-width", "8"],
                ]
            )
            let built = Fleet.Application.Test.steps(manifest: ".target(name: \"A\")", tests: false)
            #expect(built.map(\.arguments) == [["--version"], ["build", "-c", "release", "--enable-all-traits"]])
        }

        #if !os(Windows)
            @Test func `swift runs through a shell, and gets its arguments as they are`() {
                let program = Fleet.Application.Test.program(["build", "--filter", "a b"])
                #expect(program.executable == "/bin/sh")
                #expect(program.arguments.first == "-c")
                #expect(program.arguments.dropFirst(2) == ["sh", "build", "--filter", "a b"])
            }
        #endif

        @Test func `a fork's library is built with every trait and its tests run with the default traits`() {
            let steps = Fleet.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: false, forked: true, width: 8)
            #expect(
                steps.map(\.arguments) == [
                    ["--version"],
                    ["build", "-c", "release", "--enable-all-traits"],
                    ["build", "--build-tests", "-c", "release", "-Xswiftc", "-enable-testing"],
                    ["test", "-c", "release", "-Xswiftc", "-enable-testing", "--skip-build", "--experimental-maximum-parallelization-width", "8"],
                ]
            )
        }

        @Test(arguments: [false, true])
        func `twice as many tests as the machine has cores run at once, in a fork too`(forked: Swift.Bool) throws {
            let steps = Fleet.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: false, forked: forked)
            let test = try #require(steps.last?.arguments)
            #expect(test.first == "test")
            #expect(test.suffix(2) == ["--experimental-maximum-parallelization-width", "\(Swift.Int(clamping: CPU.Logical.count.underlying))"])
        }

        @Test func `on Windows each package is resolved first and built in a short folder by the native build system`() {
            let steps = Fleet.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: true, width: 8, windows: true)
            let native = ["--build-system", "native", "--scratch-path"]
            let test = ["test", "-c", "release", "--enable-all-traits", "--skip-build", "--experimental-maximum-parallelization-width", "8"]
            #expect(steps.map(\.directory) == [".", ".", ".", ".", "Tests", "Tests", "Tests"])
            #expect(
                steps.map(\.arguments) == [
                    ["--version"],
                    ["package", "resolve", "--enable-all-traits", "--scratch-path", "C:/b"],
                    Fleet.Application.Test.Limits.build + native + ["C:/b"],
                    test + native + ["C:/b"],
                    ["package", "resolve", "--enable-all-traits", "--scratch-path", "C:/t"],
                    Fleet.Application.Test.Limits.build + native + ["C:/t"],
                    test + native + ["C:/t"],
                ]
            )
        }

        @Test func `on Windows no log of the test run is written and none is read`() throws {
            #expect(try Fleet.Application.Test.Run.log(in: "/no such folder", windows: true).isEmpty)
            #expect(throws: Fleet.Error.self) { try Fleet.Application.Test.Run.log(in: "/no such folder", windows: false) }
        }

        @Test func `a crash of the package manager is told from an error of the package`() {
            for code in [127, 132, 139, -1_073_741_819] as [Int32] { #expect(Fleet.Application.Test.crashed(code)) }
            for code in [0, 1, 2] as [Int32] { #expect(!Fleet.Application.Test.crashed(code)) }
        }

        @Test func `the index is read from the checkout's build folders, or from the build directory named`() {
            #expect(
                Fleet.Application.Test.Required.stores(root: "/a", build: "") == [
                    "/a/.build/out/v5", "/a/.build/debug/index/store/v5", "/a/.build/release/index/store/v5", "/a/Tests/.build/out/v5",
                ]
            )
            #expect(
                Fleet.Application.Test.Required.stores(root: "/a", build: "/w/build") == [
                    "/w/build/out/v5", "/w/build/debug/index/store/v5", "/w/build/release/index/store/v5", "/w/build/tests/out/v5",
                ]
            )
        }

        private static func refusal(_ body: () throws(Command::Command.Error) -> Void) -> Swift.String {
            do throws(Command::Command.Error) {
                try body()
                return ""
            } catch {
                return "\(error)"
            }
        }

        @Test func `options that ask for two things at once, or for no part, are refused`() {
            func said(_ test: Fleet.Application.Test) -> Swift.String {
                var asked = test
                return Self.refusal { () throws(Command::Command.Error) in try asked.validate() }
            }
            let built = "--built goes with --required and not with --limits"
            #expect(said(.init(built: "b")).contains(built))
            #expect(said(.init(required: true, limits: true, built: "b")).contains(built))
            #expect(said(.init(required: true, built: "b")).isEmpty)
            #expect(said(.init(part: "3/2")).contains("--part is an index and a count of at most 10, such as 2/3, not 3/2"))
            let part = "--part goes with neither --required nor --limits"
            #expect(said(.init(required: true, part: "2/3")).contains(part))
            #expect(said(.init(limits: true, part: "2/3")).contains(part))
            #expect(said(.init(part: "2/3")).isEmpty)
            #expect(said(.init()).isEmpty)
        }

        #if !os(Windows)
            static let swift = """
                case "$*" in *dump-package*) echo '{"targets": []}'; exit 0 ;; esac
                echo "swift said $1"
                case "$1" in
                    build) exit "${BUILD:-0}" ;;
                    test) exit "${TEST:-0}" ;;
                    *) exit "${OTHER:-0}" ;;
                esac
                """

            private static func stage(_ manifest: Swift.String = "let package = Package(name: \"kit\", targets: [.testTarget(name: \"Kit Tests\")])\n") throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", Self.swift)
                try stage.write(manifest, to: "kit/Package.swift")
                return stage
            }

            private static func verbs(_ stage: Fleet.Application.Stage) throws -> [Swift.Substring] {
                try stage.calls.compactMap { $0.split(separator: " ").dropFirst().first }
            }

            @Test(.hang)
            func `the package and its package of tests are built and tested in turn, and each step but a build is named`() async throws {
                let stage = try Self.stage()
                try stage.write("let package = Package(name: \"tests\")\n", to: "kit/Tests/Package.swift")
                let ended = try await stage.run("test", in: "kit")
                #expect(try Self.verbs(stage) == ["--version", "package", "build", "test", "package", "build", "test"])
                let named = ended.err.split(separator: "\n").filter { $0.hasPrefix("rule codes test: ") }
                let test = "rule codes test: swift test -c release --enable-all-traits --skip-build --experimental-maximum-parallelization-width \(Fleet.Application.Test.width) in "
                #expect(named.dropLast() == ["rule codes test: swift --version in .", Swift.Substring(test + "."), Swift.Substring(test + "Tests")])
                #expect(named.last?.hasPrefix("rule codes test: tests that did not run are not judged: ") == true, "a folder with no origin/main")
                #expect(ended.err.contains("swift said --version"))
            }

            @Test(.hang)
            func `the first step that fails ends the command with its code`() async throws {
                let stage = try Self.stage()
                let failed = try await stage.run(["test", "--part", "2/3"], exit: 3, in: "kit", environment: ["TEST": "3"])
                #expect(failed.err.contains("--skip-build --experimental-maximum-parallelization-width \(Fleet.Application.Test.width) --filter "))
                #expect(failed.err.contains(" in . exited with 3\n"))
                try stage.tool("swift", "[ \"$1\" = test ] && echo \"Test Case 'A.b' started\"\n\(Self.swift)")
                let halted = try await stage.run(["test"], exit: 6, in: "kit", environment: ["TEST": "6"])
                #expect(halted.err.contains("rule codes test: a test program ended before its tests did, "))
                #expect(halted.err.contains("rule codes test:   A.b\n"))
                let unbuilt = try await stage.run(["test"], exit: 1, in: "kit", environment: ["BUILD": "3"])
                #expect((unbuilt.out + unbuilt.err).contains("the build of all of them exited with 3"))
                #expect(try Self.verbs(stage).suffix(1) != ["test"])
                let version = try await stage.run(["test"], exit: 4, in: "kit", environment: ["OTHER": "4"])
                #expect(version.err.hasSuffix("rule codes test: swift --version in . exited with 4\n"))
            }

            @Test(.hang)
            func `a package without a test target is only built`() async throws {
                let stage = try Self.stage("let package = Package(name: \"kit\")\n")
                _ = try await stage.run("test", in: "kit")
                #expect(try stage.calls == ["swift --version", "swift build -c release --enable-all-traits"])
            }

            @Test(.hang)
            func `a fork's tests are run with its own default traits`() async throws {
                let stage = try Self.stage()
                _ = try await stage.repository("kit", origin: "https://github.com/rule-forks/a-kit")
                _ = try await stage.run("test", in: "kit")
                #expect(try stage.calls.contains { $0.hasPrefix("swift test -c release -Xswiftc -enable-testing --skip-build") })
            }

            @Test(.hang)
            func `a resolve that crashes is run again, at most four times in all, and one that fails is not`() async throws {
                let stage = try Self.stage()
                try stage.tool("swift", "n=$(($(cat '\(stage.root)/left') - 1)); echo $n > '\(stage.root)/left'; [ $n -lt 0 ] && exit \"$LAST\"; kill -SEGV $$")
                for (crashes, last, code, runs) in [(2, "0", 0, 3), (9, "0", 139, 4), (0, "1", 1, 1)] as [(Swift.Int, Swift.String, Swift.Int32, Swift.Int)] {
                    try stage.write("\(crashes)", to: "left")
                    try stage.write("", to: "calls")
                    let result = await #expect(processExitsWith: .exitCode(code), observing: [\.standardErrorContent]) {
                        [root = stage.root as Swift.String, last = last as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["LAST": last])
                            let finished = try await Fleet.Application.Test.finished(["package", "resolve", "--enable-all-traits"], in: "\(root)/kit")
                            Process.Exit.normal(finished.code)
                        }
                    }
                    #expect(try stage.calls.count == runs)
                    let said = Swift.String(decoding: try #require(result).standardErrorContent, as: Swift.UTF8.self)
                    #expect(said.contains("swift package resolve crashed (139); attempt 2\n") == (runs > 1))
                    #expect(!said.contains("attempt 5"))
                }
            }

            @Test(.hang)
            func `a swift that cannot be started is named with its verb`() async throws {
                do throws(Fleet.Error) {
                    _ = try await Fleet.Application.Test.swift(["package", "resolve", "-v"], in: "/no such folder")
                    Issue.record("swift ran in a folder that is not there")
                } catch {
                    #expect("\(error)".contains("cannot run swift package resolve: "))
                }
            }

            @Test(.hang)
            func `the limits of a package without tests are measured as nothing, and what cannot be measured is said and fails nothing`() async throws {
                let stage = try Self.stage("let package = Package(name: \"kit\")\n")
                let none = try await stage.run("test", "--limits", in: "kit")
                #expect(none.out.isEmpty)
                #expect(none.err.hasSuffix("rule codes test --limits: 0 tests used 0 ms of processor time\n"))
                let unbuilt = try Self.stage()
                let ended = try await unbuilt.run("test", "--limits", in: "kit")
                #expect(ended.err.contains("rule codes test --limits: not measured: "))
                #expect(ended.err.contains("the build of . wrote no test runner"))
                try unbuilt.write("let package = Package(name: \"tests\", targets: [.testTarget(name: \"More\")])\n", to: "kit/Tests/Package.swift")
                try unbuilt.write("let package = Package(name: \"kit\")\n", to: "kit/Package.swift")
                #expect(try await unbuilt.run("test", "--limits", in: "kit").err.contains("the build of Tests wrote no test runner"))
                try unbuilt.write("", to: "calls")
                Fleet.Application.Sweep.remove("\(unbuilt.root)/kit/Tests")
                try unbuilt.write("let package = Package(name: \"kit\", targets: [.testTarget(name: \"Kit Tests\")])\n", to: "kit/Package.swift")
                _ = try await unbuilt.run("test", "--limits", in: "kit")
                #expect(try Self.verbs(unbuilt) == ["--version", "package", "build"])
            }

            @Test(.hang)
            func `tests that cannot be compared with those required are said to be not counted, and fail nothing`() async throws {
                let stage = try Self.stage()
                let after = try await stage.run(["test", "--required"], in: "kit", environment: ["OTHER": "0"])
                #expect(after.err.contains("rule codes test --required: not counted: "))
                #expect(try Self.verbs(stage).prefix(5) == ["--version", "package", "build", "test", "package"])
                try stage.write("", to: "calls")
                let built = try await stage.run(["test", "--required", "--built", "b"], in: "kit", environment: ["OTHER": "1"])
                #expect(built.err.contains("not counted: ") && built.err.contains("swift package describe failed"))
                #expect(try Self.verbs(stage) == ["package"])
            }
        #endif
    }
#endif

#if Command && !os(Windows)
    extension `Fleet.Application.Test Tests` {
        @Test(.hang)
        func `the tests a run's events hold are not missing, and a skipped one is named with its comment`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("let package = Package(name: \"kit\", targets: [.testTarget(name: \"Kit Tests\")])\n", to: "kit/Package.swift")
            let sha = try await stage.repository("kit")
            _ = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/kit", "update-ref", "refs/remotes/origin/main", sha])
            try stage.write("import Testing\n@Test func seen() {}\n@Test func gated() {}\n", to: "kit/Tests/Kit Tests/A.swift")
            let file = "\(stage.root)/kit/Tests/Kit Tests/A.swift"
            let events =
                [("seen", 2), ("gated", 3)].map { name, line in
                    #"{"kind":"test","payload":{"id":"T/\#(name)","kind":"function","name":"\#(name)","sourceLocation":{"_filePath":"\#(file)","line":\#(line)}},"version":0}"#
                } + [
                    #"{"kind":"event","payload":{"kind":"testSkipped","testID":"T/gated","messages":[{"symbol":"skip","text":"Test gated() skipped: \"only there\""}],"instant":{"absolute":1}},"version":0}"#,
                    #"{"kind":"event","payload":{"kind":"runEnded","instant":{"absolute":2},"messages":[]},"version":0}"#,
                ]
            try stage.write(events.joined(separator: "\n") + "\n", to: "events")
            try stage.tool(
                "swift",
                """
                case "$*" in *dump-package*) echo '{"targets": []}'; exit 0 ;; esac
                if [ "$1" = test ]; then
                    for word; do [ "$last" = --event-stream-output-path ] && cp '\(stage.root)/events' "$word"; last=$word; done
                fi
                exit 0
                """
            )
            let ended = try await stage.run("test", in: "kit")
            #expect(!ended.err.contains("did not run: "), "\(ended.err)")
            #expect(ended.err.contains("rule codes test: skipped: gated (Tests/Kit Tests/A.swift:3): only there\n"), "\(ended.err)")
        }
    }
#endif
