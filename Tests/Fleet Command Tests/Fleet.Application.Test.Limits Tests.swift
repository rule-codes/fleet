#if Command
    #if os(Linux)
        import Fleet_Command_Test_Support
        import Test
        import Test_Apple_Stream
        import DWARF
        import JSON
        import Kernel
        import Object_Code
        import Fleet
        import Fleet_Limits
        import Standard_Library_Extensions_Test_Support
        import Fleet_Test_Support
        import Testing

        @testable import Fleet_Command

        @Suite struct `Fleet.Application.Test.Limits Tests` {
            static let manifest = """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(
                    name: "kit",
                    targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests", dependencies: ["Kit"]), .testTarget(name: "Kit Live Tests")]
                )
                """

            static let suite = """
                import Kit
                import Testing
                @inline(never) func spin(_ rounds: Int) -> Int {
                    var value = 1
                    for index in 0..<rounds { value = (value &* 31 &+ index) ^ (value >> 3) }
                    return value
                }
                @Suite struct Kit_Tests {
                    @Test func quick() { #expect(1 + 1 == 2) }
                    @Test func `slow (a [b]*)`() { #expect(spin(600_000_000) != 1) }
                    @Test func waits() async throws { try await Nap().sleep(for: .milliseconds(300)) }
                    @Test func zz() {
                        var value = 1
                        while value != 0 { value = spin(100_000_000 + value & 1) | 1 }
                        #expect(value == 0)
                    }
                }
                """

            static let live = """
                import Testing
                @Test func waits() async throws { try await Task.sleep(for: .milliseconds(300)) }
                """

            @Test func `a run ended by the processor limit ran away, whatever time was measured`() {
                func ran(_ signal: Kernel.Signal.Number, for processor: Duration) -> Bool {
                    Fleet.Application.Test.Limits.isRunaway(code: 128 + signal.rawValue, processor: processor, runaway: 3)
                }
                #expect(ran(.cpuLimit, for: .milliseconds(2889)))
                #expect(ran(.kill, for: .seconds(8)))
                #expect(!ran(.kill, for: .milliseconds(2889)))
                #expect(!ran(.segmentation, for: .seconds(8)))
                #expect(!Fleet.Application.Test.Limits.isRunaway(code: 1, processor: .seconds(8), runaway: 3))
            }

            @Test(.hang)
            func `a slow, a waiting and a runaway test and a sleep behind an alias are each found, and a live target is let be`() async throws {
                let root = "\(try Fleet.Application.Test.Required.here(json: false).root)/.build/limits tests"
                Fleet.Application.Sweep.remove(root)
                for directory in ["Sources/Kit", "Tests/Kit Tests", "Tests/Kit Live Tests"] { try Fleet.Application.Compose.make("\(root)/\(directory)") }
                try Fleet.Application.Compose.write(Self.manifest, at: "\(root)/Package.swift")
                try Fleet.Application.Compose.write("public typealias Nap = ContinuousClock\n", at: "\(root)/Sources/Kit/Kit.swift")
                try Fleet.Application.Compose.write(Self.suite, at: "\(root)/Tests/Kit Tests/Kit Tests.swift")
                try Fleet.Application.Compose.write(Self.live, at: "\(root)/Tests/Kit Live Tests/Live Tests.swift")
                let built = try await Fleet.Application.Sweep.Lint.run(["swift"] + Fleet.Application.Test.Limits.build + ["--package-path", root])
                try #require(built.code == 0, "\(built.out)\(built.err)")

                let limits = Fleet.Application.Test.Limits(root: root, json: false, runaway: 3)
                let (findings, code) = try await limits.measured(package: "kit", directories: ["."])

                #expect(code != 0)
                #expect(
                    findings.map { "\($0.code) \($0.subject) \($0.place.map { "\($0)" } ?? "-")" } == [
                        "S1 Kit Tests Tests/Kit Tests/Kit Tests.swift:11",
                        "T3 zz() Tests/Kit Tests/Kit Tests.swift:12",
                        "T2 slow (a [b]*) Tests/Kit Tests/Kit Tests.swift:10",
                        "T2 waits() Tests/Kit Tests/Kit Tests.swift:11",
                        "T1 kit -",
                    ]
                )
                #expect(findings.first { $0.subject == "waits()" }?.advice.contains("it waits") == true)
                #expect(findings.first { $0.subject == "slow (a [b]*)" }?.advice.contains("over the limit of 200 ms") == true)
            }

            typealias Limits = Fleet.Application.Test.Limits

            static func event(_ kind: Swift.String, at second: Swift.String, of test: Swift.String = "a()") -> Swift.String {
                #"{"kind": "event", "payload": {"kind": "\#(kind)", "testID": "\#(test)", "instant": {"absolute": \#(second)}}}"#
            }

            static func function(_ test: Swift.String = "a()") -> Swift.String {
                #"{"kind": "test", "payload": {"kind": "function", "id": "\#(test)", "name": "\#(test)"}}"#
            }

            static func runner(_ body: Swift.String, named name: Swift.String = "Kit Tests", in stage: Fleet.Application.Stage) async throws -> Limits.Runner {
                let file = ".build/out/Products/Release-linux-x86_64/\(name)-test-runner"
                try stage.write("#!/bin/bash\n\(body)\n", to: "runner")
                try Fleet.Application.Compose.make("\(stage.root)/.build/out/Products/Release-linux-x86_64")
                let made = try await Fleet.Application.Sweep.Lint.run(["install", "-m", "755", "\(stage.root)/runner", "\(stage.root)/\(file)"])
                try #require(made.code == 0)
                return (name, "\(stage.root)/\(file)")
            }

            static func refusal(_ body: () async throws(Fleet.Error) -> Void) async -> Swift.String {
                do throws(Fleet.Error) {
                    try await body()
                    return ""
                } catch {
                    return "\(error)"
                }
            }

            @Test func `the runners of a build are those of its own configuration, in order, and a folder without a build has none`() async throws {
                let stage = try Fleet.Application.Stage()
                let limits = Limits(root: stage.root, json: false, runaway: 3)
                #expect(try limits.runners(in: ".").isEmpty)
                let other = try await Self.runner("", named: "Other Tests", in: stage)
                let kit = try await Self.runner("", in: stage)
                try stage.write("", to: ".build/out/Products/Release-linux-x86_64/Kit.swiftmodule")
                try stage.write("", to: ".build/out/Products/Debug-linux-x86_64/Kit Tests-test-runner")
                #expect(try limits.runners(in: ".").map(\.target) == ["Kit Tests", "Other Tests"])
                #expect(try limits.runners(in: ".").map(\.path) == [kit.path, other.path].map { $0.replacing("/.build", with: "/./.build") })
                #expect(try limits.runners(in: ".", .debug).map(\.path) == ["\(stage.root)/./.build/out/Products/Debug-linux-x86_64/Kit Tests-test-runner"])
            }

            @Test func `a debug build is not told to make its modules testable`() {
                #expect(Limits.Configuration.debug.build == ["build", "--build-tests", "-c", "debug", "--enable-all-traits"])
                #expect(Limits.Configuration.release.build == Limits.Configuration.debug.build.map { $0 == "debug" ? "release" : $0 } + ["-Xswiftc", "-enable-testing"])
            }

            @Test func `an event stream is read line by line, without what is no JSON, and one that is not there is empty`() throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("{\"kind\": 1}\n{\"kind\n\n[2]\n", to: "events")
                #expect(try Limits.records("\(stage.root)/events").count == 2)
                #expect(try Limits.records("\(stage.root)/gone").isEmpty)
            }

            @Test func `the target of an object file is the folder of its build`() {
                #expect(Limits.target(of: "/r/Kit.build/Release/Kit Tests-p.build/Objects-normal/x86_64/a.o") == "Kit Tests")
                #expect(Limits.target(of: "/r/Kit.build/a.o") == nil)
            }

            @Test func `a line of the package is named from its root, one of another package or without a number is no place`() {
                let limits = Limits(root: "/r", json: false, runaway: 3)
                #expect(limits.place(.init(file: "/r/Tests/a.swift", line: 1, column: 1)) == .init(source: "Tests/a.swift", line: 1))
                #expect(limits.place(.init(file: "/r/Tests/a.swift", line: 0, column: 1)) == nil)
                #expect(limits.place(.init(file: "/rest/a.swift", line: 1, column: 1)) == nil)
            }

            @Test(.hang)
            func `a test program's code is its own, or 128 and the signal that ended it`() async throws {
                let stage = try Fleet.Application.Stage()
                let limits = Limits(root: stage.root, json: false, runaway: 60)
                let runner = try await Self.runner(#"while [ "$1" != --event-stream-output-path ]; do shift; done; echo '{"kind": 1}' > "$2"; exit 7"#, in: stage)
                let ran = try await limits.run(runner, in: ".", filter: "x")
                #expect(ran.code == 7)
                #expect(!ran.isRunaway)
                #expect(ran.stream.ended.isEmpty)
                let gone = await Self.refusal { () async throws(Fleet.Error) in _ = try await limits.run(runner, in: "gone", filter: "x") }
                #expect(gone.contains("cannot run \(runner.path): "))
            }

            @Test(.hang)
            func `a test is judged by its runs alone: at once when one is quick, after three when all are long, and an absent one is refused`() async throws {
                let stage = try Fleet.Application.Stage()
                let limits = Limits(root: stage.root, json: false, runaway: 60)
                func answer(_ lines: [Swift.String]) throws { try stage.write(lines.joined(separator: "\n") + "\n", to: "answer") }
                let runner = try await Self.runner(
                    "echo run >> '\(stage.root)/calls'\nwhile [ \"$1\" != --event-stream-output-path ]; do shift; done; cp '\(stage.root)/answer' \"$2\"",
                    in: stage
                )
                let test = Test::Test.Apple.Stream.Function(id: "a()", name: "a()", place: nil)
                try answer([Self.function(), Self.event("testStarted", at: "1.0"), Self.event("testEnded", at: "1.5")])
                #expect(try await limits.alone(test, runner, in: ".", empty: .init(milliseconds: 60000)) == .waits(wall: .milliseconds(500), processor: .zero))
                #expect(try stage.calls.count == Fleet.Limits.reruns)
                try stage.write("", to: "calls")
                try answer([Self.function(), Self.event("testStarted", at: "1.0"), Self.event("testEnded", at: "1.1")])
                #expect(try await limits.alone(test, runner, in: ".", empty: .zero) == nil)
                #expect(try stage.calls.count == 1)
                try answer([Self.function("b()"), Self.event("testStarted", at: "1.0", of: "b()"), Self.event("testEnded", at: "1.5", of: "b()")])
                let absent = await Self.refusal { () async throws(Fleet.Error) in _ = try await limits.alone(test, runner, in: ".", empty: .zero) }
                #expect(absent.contains("the test a() did not run alone"))
                try answer([Self.function(), Self.event("testStarted", at: "1.0"), Self.event("testEnded", at: "1.5")])
                _ = try await limits.run(runner, in: ".", filter: "x")
                let silent = try await Self.runner("exit 0", named: "Silent Tests", in: stage)
                #expect(try await limits.run(silent, in: ".", filter: "x").stream.ended.isEmpty)
            }

            @Test(.hang)
            func `the first code that is a failure is the code of the measurement, and a runner without tests is none`() async throws {
                let stage = try Fleet.Application.Stage()
                let limits = Limits(root: stage.root, json: false, runaway: 60)
                for (name, code) in [("A Tests", 69), ("B Tests", 3), ("C Tests", 4)] { _ = try await Self.runner("exit \(code)", named: name, in: stage) }
                let measured = try await limits.measured(package: "kit", directories: ["."])
                #expect(measured.code == 3)
                #expect(measured.findings.isEmpty)
            }

            @Test(.hang)
            func `a run whose shell is killed is not measured`() async throws {
                let stage = try Fleet.Application.Stage()
                let limits = Limits(root: stage.root, json: false, runaway: 60)
                let runner = try await Self.runner("kill -KILL $PPID", in: stage)
                let said = await Self.refusal { () async throws(Fleet.Error) in _ = try await limits.run(runner, in: ".", filter: "x") }
                #expect(said.contains("bash gave no processor time for \(runner.path): "))
            }

            @Test(.hang)
            func `a forbidden function that is handed on and not called is found too, in a judged target only`() async throws {
                let stage = try Fleet.Application.Stage()
                let limits = Limits(root: stage.root, json: false, runaway: 60)
                try stage.write("import Glibc\npublic func nap() -> @convention(c) (UInt32) -> UInt32 { sleep }\n", to: "Tests/Nap.swift")
                let objects = "\(stage.root)/.build/out/Intermediates.noindex/Kit.build/Release"
                for target in ["Kit Tests", "Kit Live Tests", "Kit"] {
                    try Fleet.Application.Compose.make("\(objects)/\(target)-p.build")
                    let object = "\(objects)/\(target)-p.build/a.o"
                    let ran = try await Fleet.Application.Sweep.Lint.run(["swiftc", "-O", "-g", "-parse-as-library", "-c", "\(stage.root)/Tests/Nap.swift", "-o", object])
                    try #require(ran.code == 0, "\(ran.err)")
                }
                let found = try limits.symbols(in: ".", targets: ["Kit Tests", "Kit Live Tests"])
                #expect(found.map(\.code.description) == ["S1"])
                #expect(found.first?.subject == "Kit Tests")
                #expect(found.first?.place?.source == "Tests/Nap.swift")
            }

            @Test(.hang)
            func `tests whose compiled objects cannot be read are not measured`() async throws {
                let stage = try Fleet.Application.Stage()
                _ = try await Self.runner("", in: stage)
                try stage.write("no object", to: ".build/out/Intermediates.noindex/Kit.build/Release/Kit Tests-p.build/Objects-normal/x86_64/a.o")
                let limits = Limits(root: stage.root, json: false, runaway: 60)
                let said = await Self.refusal { () async throws(Fleet.Error) in _ = try await limits.measured(package: "kit", directories: ["."]) }
                #expect(said.contains("cannot read the compiled tests: "))
            }

            @Test(.hang)
            func `a finding is printed as a line, or with --json as an object that names its rule, subject, place and advice`() async throws {
                let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                    Fleet.Instance.$current.withValue(.tested) {
                        let test = Test::Test.Apple.Stream.Function(id: "a", name: "a()", place: .init(source: "Tests/a.swift", line: 7))
                        let findings = [Fleet.Limits.Finding(test, .slow(.seconds(1)))] + [.package("kit", processor: .seconds(9))].compactMap { $0 }
                        Fleet.Application.Test.Limits(root: "/r", json: false, runaway: 3).show(findings)
                        print("--")
                        Fleet.Application.Test.Limits(root: "/r", json: true, runaway: 3).show(findings)
                    }
                }
                let lines = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self).split(separator: "\n").map(Swift.String.init)
                try #require(lines.count == 5)
                #expect(lines[0].contains("T2") && lines[0].contains("Tests/a.swift:7"))
                #expect(lines[1].contains("T1"))
                let (slow, package) = (try JSON.parse(lines[3]), try JSON.parse(lines[4]))
                #expect([slow, package].map { Swift.String($0["rule"]) } == ["T2", "T1"])
                #expect([slow, package].map { Swift.String($0["subject"]) } == ["a()", "kit"])
                #expect(Swift.String(slow["file"]) == "Tests/a.swift")
                #expect(Swift.Int(slow["line"]) == 7)
                #expect(package["file"] == .null && package["line"] == .null)
                #expect(!Swift.String(slow["advice"]).isEmpty)
            }

            @Test(.hang)
            func `rule codes test --limits prints what it found and ends with the code of the tests that failed`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "echo '{\"targets\": []}'")
                try stage.write("let package = Package(name: \"kit\", targets: [.testTarget(name: \"Kit Tests\")])\n", to: "Package.swift")
                _ = try await Self.runner(
                    """
                    case "$*" in *--filter*) echo hidden ;; *) echo shown ;; esac
                    while [ "$1" != --event-stream-output-path ]; do shift; done
                    cp '\(stage.root)/answer' "$2"
                    exit 5
                    """,
                    in: stage
                )
                try stage.write([Self.function(), Self.event("testStarted", at: "1.0"), Self.event("testEnded", at: "1.5")].joined(separator: "\n") + "\n", to: "answer")
                let ended = try await stage.run("test", "--limits", exit: 5)
                #expect(ended.err.contains("rule codes test --limits: 1 tests used "))
                #expect((ended.out + ended.err).contains("shown\n"))
                #expect(!(ended.out + ended.err).contains("hidden"))
                #expect(ended.out.contains("T2\ta()\t-\ttakes 500 ms and computes for "))
            }
        }
    #endif
#endif
