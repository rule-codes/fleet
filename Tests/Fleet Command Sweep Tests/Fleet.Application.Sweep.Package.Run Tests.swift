#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import JSON
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Fleet_Shader
    import Fleet_Policy
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Package.Run {
        @Suite(.instance) struct Test {
            static let warning = "warning: '--build-system native' has been deprecated and will be removed in a future release"

            @Test
            func `a log without an error line gives its last lines, not the build system's warning`() {
                let log = "Compiling A\r\nBuild complete\r\n\r\n\(Self.warning)\r\n"
                #expect(Fleet.Application.Sweep.Package.Run.firstError(in: log) == nil)
                #expect(Fleet.Application.Sweep.Package.Run.last(in: log) == "Build complete")
                let ending = Fleet.Application.Sweep.Package.Run.ending(of: "test", with: .exited(code: 1), in: log)
                #expect(ending.hasSuffix("the last lines:\nCompiling A\nBuild complete"))
                #expect(!ending.contains("deprecated"))
            }

            @Test
            func `a fatal error is the first error`() {
                let log = "\(Self.warning)\nLINK : fatal error LNK1181: cannot open input file 'z.lib'\n"
                #expect(Fleet.Application.Sweep.Package.Run.firstError(in: log) == "LINK : fatal error LNK1181: cannot open input file 'z.lib'")
            }

            @Test
            func `a log that holds only the warning says that the step wrote nothing`() {
                let ending = Fleet.Application.Sweep.Package.Run.ending(of: "build", with: .exited(code: 1), in: Self.warning)
                #expect(ending.hasSuffix(" and wrote nothing"))
            }

            @Test
            func `the first error is the compiler's, named from its checkout, and at most 400 characters of it`() {
                typealias Run = Fleet.Application.Sweep.Package.Run
                #expect(Run.firstError(in: "error: x\n/w/fleet/a/Sources/A.swift:1:2: error: no\n") == "fleet/a/Sources/A.swift:1:2: error: no")
                #expect(Run.firstError(in: "C:\\w\\checkouts\\a\\A.swift:1:2: error: no\r\n") == "checkouts/a\\A.swift:1:2: error: no")
                #expect(Run.firstError(in: "note\nerror: \(Swift.String(repeating: "x", count: 500))")?.count == 400)
                #expect(Run.firstError(in: "/w/fleet/\(Swift.String(repeating: "x", count: 500)): error: no")?.count == 400)
                #expect(Run.firstError(in: "an error: here is none") == nil)
            }

            @Test
            func `a compile error in a checkout is owned by that dependency, one of the package itself by nobody`() {
                typealias Run = Fleet.Application.Sweep.Package.Run
                #expect(Run.owner(in: "/w/scratch/checkouts/dep/Sources/A.swift:1:2: error: no\n") == "dep")
                #expect(Run.owner(in: "C:\\s\\checkouts\\dep\\A.swift:1:2: error: no\n") == "dep")
                #expect(Run.owner(in: "/w/fleet/a/Sources/A.swift:1:2: error: no\n") == nil)
                #expect(Run.owner(in: "/w/checkouts//A.swift:1:2: error: no\n") == nil)
                #expect(Run.owner(in: "Building\n") == nil)
            }

            @Test
            func `a crash is told by its signal, and a stopped program is none`() {
                typealias Run = Fleet.Application.Sweep.Package.Run
                #expect(Run.crashed(.signaled(signal: 4)) && Run.crashed(.signaled(signal: 11)))
                #expect(!Run.crashed(.signaled(signal: 9)) && !Run.crashed(.stopped(signal: 11)))
                #expect(Run.limited(.exited(code: 137)))
            }

            @Test
            func `a line is said without the package's own colour and at most 300 characters of the last`() {
                typealias Run = Fleet.Application.Sweep.Package.Run
                #expect(Run.last(in: "").isEmpty)
                #expect(Run.last(in: Swift.String(repeating: "x", count: 500)).count == 300)
                let ending = Run.ending(of: "build", with: .exited(code: 2), in: (0..<12).map { "line \($0)" }.joined(separator: "\n"))
                #expect(ending == "build ended with \(Process.Status.exited(code: 2)) and no error line; the last lines:\n" + (2..<12).map { "line \($0)" }.joined(separator: "\n"))
            }

            @Test
            func `a folder imports a test framework when one Swift file in it does`() throws {
                #if !os(Windows)
                    typealias Run = Fleet.Application.Sweep.Package.Run
                    let stage = try Fleet.Application.Stage()
                    #expect(try !Run.imports(test: "\(stage.root)/gone"))
                    try stage.write("import Foundation\n", to: "a/b/A.swift")
                    try stage.write("import Testing\n", to: "a/notes.txt")
                    #expect(try !Run.imports(test: "\(stage.root)/a"))
                    try stage.write("import XCTest\n", to: "a/b/c/B.swift")
                    #expect(try Run.imports(test: "\(stage.root)/a"))
                #endif
            }

            #if !os(Windows)
                typealias Repositories = Fleet.Application.Stage.Repositories

                @Test
                func `where no scratch folder can be removed, that is said`() throws {
                    let stage = try Fleet.Application.Stage()
                    for number in 0..<100 { try Fleet.Application.Compose.make("\(stage.root)/\(number == 0 ? "s" : "s-\(number)")") }
                    do throws(Fleet.Error) {
                        _ = try Fleet.Application.Sweep.Package.Run.clean("\(stage.root)/s", delete: { _ in })
                        Issue.record("a folder that is still there was used")
                    } catch {
                        #expect("\(error)".contains("no scratch folder at \(stage.root)/s could be removed"))
                    }
                }

                @Test(.hang)
                func `a scratch folder whose removal fails is passed over`() throws {
                    let stage = try Fleet.Application.Stage()
                    try Fleet.Application.Compose.make("\(stage.root)/s")
                    let next = try Fleet.Application.Sweep.Package.Run.clean("\(stage.root)/s") { path throws(File.System.Delete.Error) in
                        try File.System.Delete.delete(at: "\(path)/gone", contents: .kept)
                    }
                    #expect(next == "\(stage.root)/s-1")
                }

                @Test
                func `a run that has not read the compiler's version yet has no shard`() throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("[]", to: "heads.json")
                    try stage.write("[]", to: "graph.json")
                    try stage.write(#"{"parts": [{"id": "g", "tested": [], "members": [], "files": 0}]}"#, to: "plan.json")
                    let run = try Fleet.Application.Sweep.Package.Run(.init(platform: "ios", part: "g", work: stage.root))
                    #expect(try run.shard() == nil)
                }

                @Test
                func `a repository without an owner has a mirror under its own name`() {
                    let mirrors = Fleet.Application.Sweep.Package.Run.mirrors(["a/b/c", "d"], in: "/f")["object"].array ?? []
                    #expect(mirrors.map { Swift.String($0["mirror"]) } == ["/f/c", "/f/c", "/f/d", "/f/d"])
                }

                @Test(.hang)
                func `on Windows and with default traits, each way a package can end has its own state and reason`() async throws {
                    var fleet = try Repositories()
                    try await fleet.add("passes", answers: ["test": Repositories.passed])
                    try await fleet.add("untested", manifest: "let package = Package(name: \"p\")\n")
                    try await fleet.add("silent", answers: ["test": "echo done"])
                    try await fleet.add("targetless", answers: ["dump": "echo '{\"targets\": []}'"], files: [:])
                    try await fleet.add("sourceless", answers: ["dump": "echo '{\"targets\": [{\"name\": \"P\"}]}'", "test": Repositories.passed], files: [:])
                    try await fleet.add("undumped", answers: ["dump": "echo '/w/fleet/undumped/Package.swift:3:1: error: no such argument'; exit 1"], files: [:])
                    try await fleet.add("closed", answers: ["resolve": "echo 'fatal: could not read Username for x'; exit 1"])
                    try await fleet.add("invalid", answers: ["resolve": "echo \"error: 'p': Invalid manifest\"; exit 1"])
                    try await fleet.add("unresolved", answers: ["resolve": "echo 'error: no version'; exit 1"])
                    try await fleet.add("slow", answers: ["resolve-1": "echo Fetching; exit 124", "test": Repositories.passed])
                    try await fleet.add("crashing", answers: ["resolve": "exit 139"])
                    try await fleet.add("mismatched", answers: ["resolve": "mkdir -p \"$scratch/checkouts/passes\""])
                    try await fleet.add("broken", answers: ["build": "echo '/w/fleet/broken/A.swift:1:2: error: no'; exit 1"])
                    try await fleet.add("above", answers: ["build": "echo '/s/checkouts/dep/A.swift:1:2: error: no'; exit 1"])
                    try await fleet.add("once", answers: ["build-1": "exit 139", "test": Repositories.passed])
                    try await fleet.add("twice", answers: ["build": "echo 'Please submit a bug report'; exit 1"])
                    try await fleet.add("both", answers: ["build": "echo '/w/fleet/both/A.swift:1:2: error: no'; echo 'Please submit a bug report'; exit 1"])
                    try await fleet.add("failing", answers: ["test": "echo '✘ Test a() failed after 0.1 seconds with 1 issue.'; exit 1"])
                    let wordy = Swift.String(repeating: "x", count: 300)
                    try await fleet.add("wordy", answers: ["build": "echo 'error: \(wordy)'; exit 1"])
                    try await fleet.add("unwordy", answers: ["resolve": "echo 'error: \(wordy)'; exit 1"])
                    try await fleet.add("quiet", answers: ["build": "echo Compiling; exit 1"])
                    try await fleet.add("crash", answers: ["build": "echo 'error: compile command failed due to signal 6'; exit 1"])
                    try await fleet.add("endless", answers: ["resolve": "echo Fetching; exit 124"])
                    try await fleet.add("offline", answers: ["resolve": "echo 'error: Failed to clone repository x'; exit 1"])
                    try await fleet.add("hushed", answers: ["resolve": "echo 'Failed to clone repository x'; exit 1"])
                    try await fleet.add("full", answers: ["resolve": "mkdir -p \"$scratch/build\"", "build": "echo 'error: No space left on device'; exit 1"])
                    try stage(fleet, holds: "work/fleet/unborn/.git/empty")
                    fleet.state("unborn", sha: Swift.String(repeating: "a", count: 40))

                    let ended = try await fleet.sweep("windows", also: ["unnamed"])
                    let results = try fleet.results()
                    func said(_ name: Swift.String) -> Swift.String { results[name].map { "\($0.state.rawValue): \($0.detail)" } ?? "none" }
                    #expect(results.count == 28)
                    #expect(said("passes").hasPrefix("green: "))
                    #expect(results["passes"]?.tests == 3 && results["passes"]?.passed == 3)
                    #expect(said("untested") == "green: ")
                    #expect(results["untested"]?.untested == "its manifest declares no test target")
                    #expect(said("silent").hasPrefix("notrun: it builds, but no test is known to have run"))
                    #expect(said("targetless") == "empty: it declares no target")
                    #expect(said("sourceless").hasPrefix("green: "))
                    #expect(said("undumped") == "red: fleet/undumped/Package.swift:3:1: error: no such argument")
                    #expect(said("closed") == "notrun: its resolve needs a repository this runner cannot read")
                    #expect(results["closed"]?.attempts?.map(\.kind) == [.failed])
                    #expect(said("invalid") == "red: error: 'p': Invalid manifest")
                    #expect(said("unresolved") == "notrun: resolve failed without a verdict on the package: error: no version")
                    #expect(results["slow"]?.state == .green)
                    #expect(results["slow"]?.attempts?.map(\.kind) == [.machine, .passed])
                    #expect(results["slow"]?.attempts?.first?.detail == "the resolve ended with \(Process.Status.exited(code: 124))")
                    #expect(said("crashing") == "notrun: SwiftPM crashed in resolve (\(Process.Status.exited(code: 139)))")
                    #expect(said("mismatched").hasPrefix("notrun: a dependency did not resolve at the sweep's head: passes is at , not "))
                    #expect(said("broken") == "red: fleet/broken/A.swift:1:2: error: no")
                    #expect(said("above") == "notbuilt: it depends on dep: checkouts/dep/A.swift:1:2: error: no")
                    #expect(results["once"]?.state == .green)
                    #expect(results["once"]?.attempts?.map(\.kind) == [.crashed, .passed])
                    #expect(said("twice").hasPrefix("red: the compiler crashed twice: "))
                    #expect(said("wordy").hasSuffix(wordy) && said("unwordy").hasSuffix(wordy))
                    #expect(ended.out.contains("red wordy error: \(wordy)\n") && !ended.out.contains("notrun unwordy resolve failed without a verdict on the package: error: \(wordy)"))
                    #expect(ended.out.contains("the resolve of slow ended with \(Process.Status.exited(code: 124)); once more on a clean scratch folder\n"))
                    #expect(ended.out.contains("Please submit a bug report; once more\n"))
                    #expect(try fleet.calls(of: "twice", "build") == 2 && fleet.calls(of: "broken", "build") == 1)
                    let tests = try fleet.stage.calls.filter { $0.hasPrefix("swift test ") }
                    let bound = Fleet.Application.Test.bound().joined(separator: " ")
                    #expect(!tests.isEmpty && tests.allSatisfy { $0.contains(bound) })
                    let mirrors = try fleet.stage.text("work/mirrors.json")
                    #expect(mirrors.contains("https://github.com/rule-codes/passes") && !mirrors.contains("unborn"))
                    #expect(try fleet.stage.text("work/fleet/passes/.swiftpm/configuration/mirrors.json") == mirrors)
                    #expect(said("quiet") == "red: \(Fleet.Application.Sweep.Package.Run.ending(of: "build", with: .exited(code: 1), in: "Compiling"))")
                    #expect(said("crash") == "red: the compiler crashed twice: error: compile command failed due to signal 6")
                    #expect(said("endless") == "notrun: resolve reached its time limit while the package ran alone, after: Fetching")
                    #expect(said("offline") == "notrun: the resolve needed the network and failed: error: Failed to clone repository x")
                    #expect(results["offline"]?.attempts?.map(\.kind) == [.network, .network, .network])
                    #expect(said("hushed") == "notrun: the resolve needed the network and failed: ")
                    #expect(said("both") == "red: the compiler crashed twice: fleet/both/A.swift:1:2: error: no Please submit a bug report")
                    #expect(results["failing"]?.attempts?.last?.tests == ["a()"])
                    #expect(said("full") == "notrun: build failed without a verdict on the package: error: No space left on device")
                    #expect(said("unborn").hasPrefix("notrun: its checkout could not be fetched: "))
                    #expect(said("unnamed") == "notrun: its checkout could not be fetched: the heads do not name it")
                    #expect(results["unnamed"]?.attempts?.map(\.kind) == Swift.Array(repeating: .network, count: 4))
                    #expect(try fleet.calls(of: "full", "resolve") == 3)
                    #expect(try fleet.calls(of: "broken", "resolve") == 1)
                    #expect(ended.out.contains("full failed by the machine or the network, not by the package; it runs again"))
                    #expect(ended.out.hasSuffix("results: empty 1, green 5, notbuilt 1, notrun 12, red 9\n"))
                    #expect(ended.out.contains("green passes "))
                    #expect(try fleet.stage.calls.contains { $0.hasPrefix("swift build --enable-all-traits --scratch-path ") })
                    #expect(try !fleet.stage.exists("work/scratch"))
                    #expect(try fleet.stage.text("work/toolchain-g.json").contains("Swift version 6.4 (test)"))
                    #expect(try fleet.stage.text("work/timing.json") == fleet.stage.text("work/timing-g.json"))
                }

                private func stage(_ fleet: Repositories, holds file: Swift.String) throws { try fleet.stage.write("", to: "\(file)") }

                @Test(.hang)
                func `a package of tests beside the package is measured too, and its tests are added`() async throws {
                    var fleet = try Repositories()
                    let nested = ["Sources/P/P.swift": "", "Tests/Package.swift": Repositories.tested, "Tests/Sources/Q/Q.swift": ""]
                    try await fleet.add("two", answers: ["test": Repositories.passed, "Tests/test": Repositories.passed], files: nested)
                    try await fleet.add("half", answers: ["test": Repositories.passed, "Tests/build": "echo 'error: no'; exit 1"], files: nested)
                    try await fleet.add("unproven", answers: ["test": Repositories.passed, "Tests/test": "echo done"], files: nested)
                    _ = try await fleet.sweep("linux-default", "--flag=-v", "--scratch", "\(fleet.stage.root)/s")
                    let results = try fleet.results()
                    #expect(results["two"]?.state == .green)
                    #expect(results["two"]?.tests == 6)
                    #expect(results["half"]?.state == .red)
                    #expect(results["unproven"]?.state == .notrun)
                    #expect(try fleet.stage.calls.contains { $0 == "swift build -v --scratch-path \(fleet.stage.root)/s" })
                    #expect(try fleet.stage.calls.contains { $0.hasPrefix("swift test -v --scratch-path ") })
                }

                @Test(.hang)
                func `a fork's tests are read from its event stream or its reports, and those that did not pass are named`() async throws {
                    var fleet = try Repositories()
                    let report = #"<testsuite><testcase classname="P.A" name="b()"><failure message="no"/></testcase></testsuite>"#
                    try await fleet.add(
                        "reported",
                        owner: "rule-forks",
                        answers: ["test": "echo '\(report)' > \"${xunit%.xml}-swift-testing.xml\"; echo '✘ Test b() failed after 0.1 seconds with 1 issue.'; exit 1"]
                    )
                    try await fleet.add("streamed", owner: "rule-forks", answers: ["test": "cat \"$TMPDIR/events\" > \"$events\"; \(Repositories.passed)"])
                    try await fleet.add(
                        "ended",
                        owner: "rule-forks",
                        answers: ["test": "cat \"$TMPDIR/events\" > \"$events\"; echo 'Test run with 1 test in 1 suite failed after 0.1 seconds with 1 issue.'; exit 1"]
                    )
                    let lost = #"<testsuite><testcase classname="P.A" name="b()"><failure message="no"/></testcase></testsuite>"#
                    let failing = [
                        "echo '\(lost)' > \"${xunit%.xml}-swift-testing.xml\"",
                        "echo 'Test run started.'",
                        "echo '✘ Test b() failed after 0.1 seconds with 1 issue.'",
                        "echo 'Test run with 3 tests in 1 suite failed after 0.1 seconds with 1 issue.'",
                        "exit 1",
                    ].joined(separator: "; ")
                    for (name, place) in [("listed", ""), ("elsewhere", " on Windows")] {
                        let stated = #""differences": ["test `P.A.b()`\#(place): the upstream reads what no standard holds."]"#
                        try await fleet.add(name, owner: "rule-forks", node: stated, answers: ["test": failing])
                    }
                    let unread = "\(Repositories.passed); echo 'error: Line 5: no such event'; exit 1"
                    try await fleet.add("unread", owner: "rule-forks", answers: ["test": "cat \"$TMPDIR/events\" > \"$events\"; \(unread)"])
                    try await fleet.add("stale", owner: "rule-forks", answers: ["test": Repositories.passed])
                    try await fleet.add("reread", answers: ["test": unread])
                    let test = #"{"kind": "test", "payload": {"kind": "function", "id": "P.A/b()/A.swift:1:2", "name": "b()"}}"#
                    let events = ["testStarted", "issueRecorded", "testEnded", "runEnded"].map {
                        #"{"kind": "event", "payload": {"kind": "\#($0)", "testID": "P.A/b()/A.swift:1:2", "instant": {"absolute": 1.0}}}"#
                    }
                    try fleet.stage.write(([test] + events).joined(separator: "\n") + "\n", to: "events")
                    try fleet.stage.write(([test] + events).joined(separator: "\n") + "\n", to: "work/logs/stale.events.jsonl")
                    _ = try await fleet.sweep("linux-default")
                    let results = try fleet.results()
                    #expect(results["reported"]?.state == .red)
                    #expect(results["reported"]?.owner == "rule-forks")
                    #expect(results["reported"]?.unpassed == [.init(test: "P.A/b()", outcome: .failed, reason: "no")])
                    #expect(results["stale"]?.state == .green && results["stale"]?.unpassed?.isEmpty != false)
                    #expect(results["streamed"]?.state == .green)
                    #expect(results["ended"]?.unpassed?.isEmpty == false)
                    #expect(results["ended"]?.state == .red)
                    #expect(results["unread"]?.state == .green)
                    #expect(results["reread"]?.state == .red)
                    #expect(results["listed"]?.state == .green)
                    #expect(results["listed"]?.detail == "its tests pass but those census lists as a difference: P.A/b()")
                    #expect(results["listed"]?.unpassed == [.init(test: "P.A/b()", outcome: .failed, reason: "no")])
                    #expect(results["listed"]?.tests == results["listed"]?.passed)
                    #expect(results["elsewhere"]?.state == .red)
                    #expect(try fleet.stage.calls.contains { $0.contains("swift test --xunit-output ") && $0.contains(" --event-stream-version 6.3 --event-stream-output-path ") })
                }

                @Test(.hang)
                func `on Windows the tests a fork's crash left out run apart, and only a listed crash stays green`() async throws {
                    var fleet = try Repositories()
                    let runs = """
                        case "$*" in
                        "test list"*) printf 'P.A/testA\\nP.A/testB\\nP.A/testC\\nP.A/testD\\n' ;;
                        *)
                            filter=; last=
                            for word; do [ "$last" = --filter ] && filter=$word; last=$word; done
                            failed=0
                            for name in testA testB testC testD; do
                                [ -z "$filter" ] || echo "P.A/$name" | grep -qE "$filter" || continue
                                echo "Test Case 'A.$name' started"
                                case $name in
                                testB) echo 'Swift/Array.swift:1: Fatal error: Index out of range'; exit 1 ;;
                                testC) echo "Test Case 'A.$name' failed (0.1 seconds)"; failed=1 ;;
                                *) echo "Test Case 'A.$name' passed (0.1 seconds)" ;;
                                esac
                            done
                            echo "Test Suite 'Selected tests' passed at 1"
                            echo 'Executed 1 test, with 0 failures'
                            exit $failed ;;
                        esac
                        """
                    let stated = ["P.A.testB", "P.A.testC"].map { "\"test `\($0)`: the original reads what no standard holds.\"" }
                    for (name, listed) in [("unlisted", stated.suffix(1)), ("listed", stated.suffix(2))] {
                        let node = "\"differences\": [\(listed.joined(separator: ", "))]"
                        try await fleet.add(name, owner: "rule-forks", node: node, answers: ["test": runs])
                    }
                    _ = try await fleet.sweep("windows")
                    let results = try fleet.results()
                    for name in ["unlisted", "listed"] {
                        #expect(results[name]?.unpassed?.map(\.test) == ["P.A/testB", "P.A/testC"], "\(name): \(results[name]?.detail ?? "")")
                    }
                    #expect(results["unlisted"]?.state == .red)
                    #expect(results["listed"]?.state == .green, "\(results["listed"]?.detail ?? "")")
                    #expect(results["listed"]?.tests == 2 && results["listed"]?.passed == 2)
                    #expect(try fleet.stage.calls.contains { $0.contains("swift test --skip-build --filter ") })
                }

                @Test(.hang)
                func `on Windows a fork whose tests its original cannot compile there either is built and not tested, and a gap of the fork stays red`() async throws {
                    var fleet = try Repositories()
                    let getgid = "Tests/PTests/A.swift:1:2: error: cannot find 'getgid' in scope"
                    let dump = #"echo '{"targets": [{"name": "PTests", "type": "test"}, {"name": "Own", "type": "test"}]}'"#
                    let text = "import XCTest\n"
                    let library = "Sources/CZ/shim.h:1:2: error: 'zlib.h' file not found"
                    let cases: [(name: Swift.String, failing: Swift.String, kept: Swift.String, own: Swift.String, original: Swift.String)] = [
                        ("unbuilt", getgid, text, "exit 0", library),
                        ("same", getgid, text, "exit 0", getgid),
                        ("builds", getgid, text, "exit 0", ""),
                        ("changed", getgid, "import Testing\n", "exit 0", library),
                        ("library", "Sources/P/P.swift:1:2: error: no", text, "exit 0", library),
                        ("written", getgid, text, "echo '/w/fleet/written/Tests/Own/B.swift:1:2: error: no'; exit 1", library),
                        ("offline", getgid, text, "exit 0", "Failed to clone repository x"),
                    ]
                    let node = #""baseline": "\#(Swift.String(repeating: "a", count: 40))""#
                    var originals = ""
                    for one in cases {
                        try await fleet.add(
                            one.name,
                            owner: "rule-forks",
                            node: node,
                            answers: [
                                "dump": dump, "build": "case \"$*\" in *'--target Own'*) \(one.own) ;; *--target*) echo \"/w/fleet/\(one.name)/\(one.failing)\"; exit 1 ;; esac",
                                "test": "echo \"/w/fleet/\(one.name)/\(one.failing)\"; exit 1",
                            ],
                            files: ["Sources/P/P.swift": "", "Tests/PTests/A.swift": text, "Tests/Own/B.swift": ""]
                        )
                        try fleet.stage.write(one.kept, to: "work/originals/\(one.name)/Tests/PTests/A.swift")
                        try fleet.stage.write("", to: "work/originals/\(one.name)/.git/HEAD")
                        let failure = one.original.isEmpty ? "exit 0" : "echo \"/w/originals/\(one.name)/\(one.original)\"; exit 1"
                        originals += "*/originals/\(one.name)) \(failure) ;;\n"
                    }
                    try fleet.stage.write("case \"$PWD\" in\n\(originals)esac\n", to: "answers/build")
                    _ = try await fleet.sweep("windows")
                    let results = try fleet.results()
                    for name in ["unbuilt", "same"] {
                        #expect(results[name]?.state == .green, "\(name): \(results[name]?.detail ?? "")")
                        #expect(results[name]?.untested?.contains("Tests/PTests/A.swift:1:2: error: cannot find 'getgid' in scope") == true)
                        #expect(results[name]?.tests == nil)
                    }
                    #expect(results["unbuilt"]?.untested?.contains("'zlib.h' file not found") == true)
                    for name in ["builds", "changed"] { #expect(results[name]?.detail == "fleet/\(name)/\(getgid)") }
                    for name in ["builds", "changed", "library", "written"] { #expect(results[name]?.state == .red, "\(name): \(results[name]?.detail ?? "")") }
                    #expect(results["written"]?.detail == "fleet/written/Tests/Own/B.swift:1:2: error: no")
                    #expect(results["offline"]?.state == .notrun)
                    #expect(results["offline"]?.attempts?.map(\.kind) == [.network, .network, .network])
                }

                @Test(.hang, arguments: ["", #"{"paths": {"runtimeResourcePath": "/a\u0000b"}, "target": {"triple": "t"}}"#])
                func `a compiler that names no usable folder of libraries links none`(info: Swift.String) async throws {
                    var fleet = try Repositories()
                    try await fleet.add("library", answers: ["dump": Self.dump((name: "P", type: "regular"))])
                    try fleet.stage.write(info, to: "info")
                    try fleet.stage.write("cat \"$TMPDIR/info\"\n", to: "answers/./info")
                    try fleet.release()
                    _ = try await fleet.sweep("embedded")
                    #expect(try fleet.results()["library"]?.state == .green)
                    #expect(try !fleet.stage.text("work/embedded-toolset.json").contains("-L"))
                }

                static func dump(_ targets: (name: Swift.String, type: Swift.String)...) -> Swift.String {
                    let targets = targets.map { #"{"name": "\#($0.name)", "type": "\#($0.type)", "dependencies": []}"# }
                    return "echo 'warning: x'; echo '{\"targets\": [\(targets.joined(separator: ", "))]}'"
                }

                @Test(.hang)
                func `a library that only the released toolchain cannot build is red and names it`() async throws {
                    var fleet = try Repositories()
                    try await fleet.add("old", answers: ["dump": Self.dump((name: "P", type: "regular")), "build-1": "echo 'error: no'; exit 1"])
                    try fleet.release()
                    _ = try await fleet.sweep("embedded")
                    let result = try fleet.results()["old"]
                    #expect(result?.state == .red)
                    #expect(result?.detail == "\(Fleet.Application.Sweep.Released.kit): error: no")
                    #expect(try fleet.calls(of: "old", "build") == 1)
                }

                @Test(.hang)
                func `a released toolchain that cannot be installed leaves the package notrun`() async throws {
                    var fleet = try Repositories()
                    try await fleet.add("library", answers: ["dump": Self.dump((name: "P", type: "regular"))])
                    try fleet.stage.tool("curl", "exit 22")
                    _ = try await fleet.sweep("embedded")
                    let result = try fleet.results()["library"]
                    #expect(result?.state == .notrun)
                    #expect(result?.detail.hasPrefix("the released toolchain could not be installed: ") == true)
                }

                @Test(.hang)
                func `for Embedded Swift each library target is built by itself and each Embedded test program is run`() async throws {
                    var fleet = try Repositories()
                    let library = Self.dump((name: "P", type: "regular"))
                    let program = Self.dump((name: "P", type: "regular"), (name: "P Embedded Tests", type: "executable"))
                    try await fleet.add("library", answers: ["dump": library])
                    try await fleet.add("stated", node: #""target": "Stated""#, answers: ["dump": library])
                    try await fleet.add("tests", answers: ["dump": library], files: ["Sources/P/P.swift": "import Testing\n"])
                    try await fleet.add("undumped", answers: ["dump": "echo 'error: no'; exit 1"])
                    try await fleet.add("unbuilt", answers: ["dump": library, "build": "echo 'error: no'; exit 1"])
                    try await fleet.add("program", answers: ["dump": program])
                    try await fleet.add("programs", answers: ["dump": Self.dump((name: "Embedded Tests", type: "executable"), (name: "P Embedded Tests", type: "executable"))])
                    try await fleet.add("unlinked", answers: ["dump": program, "product": "echo 'error: no'; exit 1"])
                    try await fleet.add("dies", answers: ["dump": program, "run": "exit 139"])
                    try await fleet.add("garbled", answers: ["dump": "echo 'no JSON {'"])
                    let elsewhere = #"echo '{"targets": [{"name": "P", "type": "regular", "path": "Other", "dependencies": []}]}'"#
                    try await fleet.add("elsewhere", answers: ["dump": elsewhere], files: ["Other/P.swift": "import XCTest\n", "Sources/P/P.swift": ""])
                    try await fleet.add("stops", answers: ["dump": program, "run": "echo 'Fatal error: no'; exit 3"])
                    try fleet.stage.write("echo '{\"paths\": {\"runtimeResourcePath\": \"\(fleet.stage.root)/r\"}, \"target\": {\"triple\": \"t\"}}'\n", to: "answers/./info")
                    try fleet.stage.write("", to: "r/embedded/t/libswiftEmbeddedPlatformPOSIX.a")
                    try fleet.release()
                    _ = try await fleet.sweep("embedded")
                    let results = try fleet.results()
                    func said(_ name: Swift.String) -> Swift.String { results[name].map { "\($0.state.rawValue): \($0.detail)" } ?? "none" }
                    #expect(said("library") == "green: ")
                    #expect(results["library"]?.untested == "it declares no Embedded test program")
                    #expect(said("stated") == "green: ")
                    #expect(said("tests").hasPrefix("notrun: it has no library target Embedded Swift can build ("))
                    #expect(said("undumped") == "red: error: no")
                    #expect(said("unbuilt") == "red: \(Fleet.Application.Sweep.Released.kit): error: no")
                    #expect(said("program") == "green: its Embedded test program passes")
                    #expect(results["program"]?.tests == 1 && results["program"]?.testing != nil)
                    #expect(said("programs") == "green: its 2 Embedded test programs pass")
                    #expect(results["programs"]?.tests == 2)
                    #expect(said("unlinked") == "red: error: no")
                    #expect(said("dies") == "red: the Embedded test program P Embedded Tests crashed while the package ran alone (\(Process.Status.exited(code: 139))): ")
                    for name in ["garbled", "elsewhere"] { #expect(said(name).hasPrefix("notrun: it has no library target Embedded Swift can build ("), "\(name)") }
                    #expect(said("stops") == "red: Fatal error: no")
                    let calls = try fleet.stage.calls
                    #expect(calls.contains { $0.contains(" --target Stated ") })
                    #expect(calls.contains { $0.hasPrefix("swift build -c release --swift-sdk ") && $0.contains(" --target Stated ") })
                    #expect(calls.contains { $0.hasPrefix("swift run --build-system native --toolset ") && $0.hasSuffix(" P Embedded Tests") })
                    let toolset = try fleet.stage.text("work/embedded-toolset.json")
                    #expect(toolset.contains(#""-enable-experimental-feature","Embedded","-L","\#(fleet.stage.root)/r/embedded/t","-lswiftEmbeddedPlatformPOSIX""#))
                }

                @Test(.hang)
                func `for a device each package's scheme is built by Xcode, on every platform its row admits`() async throws {
                    var fleet = try Repositories()
                    let listed = #"echo '{"workspace": {"schemes": ["P", "p-Package"]}}'"#
                    try await fleet.add("built", node: #""platforms": "ios""#, answers: ["list": listed])
                    try await fleet.add("unstated", answers: ["list": listed])
                    fleet.nodes.removeLast()
                    try await fleet.add("unlisted", answers: ["list": "echo 'error: no'; exit 1"])
                    try await fleet.add("schemeless", answers: ["list": #"echo '{"workspace": {"schemes": []}}'"#])
                    try await fleet.add("half", answers: ["list": listed, "tvOS": "echo '/w/fleet/half/A.swift:1:2: error: no'; exit 1"])
                    try await fleet.add("moved", answers: ["list": listed, "iOS": "mkdir -p \"${TMPDIR}/work/scratch/checkouts/built\"", "tvOS": "rm -rf \"${TMPDIR}/work/scratch/checkouts\""])
                    try await fleet.add("again", answers: ["list": listed, "iOS-1": "echo 'error: No space left on device'; exit 1"])
                    let ended = try await fleet.sweep("ios,tvos", "--flag=-quiet")
                    let (ios, tvos) = (try fleet.results("ios/"), try fleet.results("tvos/"))
                    #expect(ended.out.contains("built was resolved and listed in "))
                    #expect(ios["built"]?.detail == "built for iOS with the scheme p-Package")
                    #expect(ios["built"]?.untested == "a sweep of iOS builds and runs no test")
                    #expect(tvos["built"]?.state == .offplatform)
                    #expect(ios["unstated"]?.state == .green && tvos["unstated"]?.state == .green)
                    #expect(ios["unlisted"]?.state == .red && tvos["unlisted"]?.state == .red)
                    #expect(ios["schemeless"]?.detail == "Xcode lists no scheme that builds the whole package")
                    #expect(ios["half"]?.state == .green && tvos["half"]?.detail == "fleet/half/A.swift:1:2: error: no")
                    #expect(ios["moved"]?.detail.hasPrefix("Xcode built a dependency at another commit than the sweep's head: built is at ") == true)
                    #expect(tvos["moved"]?.state == .green)
                    #expect(ios["again"]?.attempts?.map(\.kind) == [.machine, .passed])
                    #expect(tvos["again"]?.attempts?.map(\.kind) == [.passed])
                    #expect(try !fleet.stage.exists("work/results-g.jsonl"))
                    #expect(ended.out.contains("green built ios built for iOS with the scheme p-Package\n"))
                    #expect(try fleet.stage.calls.contains { $0.hasPrefix("xcodebuild build -scheme p-Package -destination generic/platform=iOS ") && $0.hasSuffix(" CODE_SIGNING_ALLOWED=NO -quiet") })
                }

                @Test(.hang)
                func `a list's result is kept, taken again for the same commit, and each build has the list's versions`() async throws {
                    var fleet = try Repositories()
                    try await fleet.add("built", answers: ["list": #"echo '{"project": {"schemes": ["P"]}}'"#])
                    try await fleet.add("other", answers: ["list": "echo 'error: no'; exit 1"])
                    let heads = try fleet.heads.map { try JSON.parse($0) }
                    let list = try Sweep::Sweep.List(
                        heads.map { head in
                            .init(name: "rule-codes/\(Swift.String(head["name"]))", commit: try #require(Git.Object.ID(rawValue: Swift.String(head["sha"]))), role: .row)
                        }
                    )
                    try fleet.stage.write(list.text, to: "work/list.json")
                    _ = try await fleet.sweep("ios")
                    #expect(try fleet.stage.text("work/fleet/built/Package.resolved") == list.resolved)
                    let kept = try fleet.stage.text("work/keyed-ios--g.jsonl")
                    #expect(kept.split(separator: "\n").count == 2)
                    #expect(try fleet.results()["built"]?.origin == nil)

                    try fleet.stage.write(kept, to: "work/listed-ios.jsonl")
                    let again = try await fleet.sweep("ios")
                    #expect(again.out.contains("green built ios built for iOS with the scheme P (reused from "))
                    #expect(try fleet.results()["built"]?.origin != nil)
                    #expect(try fleet.calls(of: "built", "resolve") == 1)
                    #expect(try fleet.stage.text("work/keyed-ios--g.jsonl").split(separator: "\n").count == 4)
                }

                @Test(.hang)
                func `a repository this runner cannot read, and one the time did not reach, are not run`() async throws {
                    var fleet = try Repositories()
                    try await fleet.add("late")
                    _ = try await fleet.sweep("windows", "--started", "1", "--image", "ubuntu-x")
                    #expect(try fleet.results()["late"]?.detail == "the part's time ran out before this package")
                    #expect(try fleet.stage.text("work/toolchain-g.json").contains("ubuntu-x"))
                    let late = try await fleet.sweep("windows", "--deadline", "0")
                    #expect(try fleet.results()["late"]?.detail == "the part's time ran out before this package")
                    #expect(late.out.hasSuffix("results: notrun 1\n"))
                    fleet.members.append("closed")
                    fleet.heads.append(#"{"name": "closed", "sha": "", "unreadable": true}"#)
                    _ = try await fleet.sweep("windows")
                    #expect(try fleet.results()["closed"]?.detail == "it takes a repository this runner cannot read")
                    #expect(try fleet.results()["closed"]?.attempts?.map(\.kind) == [.failed])
                }

                @Test(.hang)
                func `a folder that cannot be written stops the group, and each package without a result says so`() async throws {
                    var fleet = try Repositories()
                    try await fleet.add("first", answers: ["test": Repositories.passed])
                    try await fleet.add("second", files: ["Sources/P/P.swift": "", ".swiftpm": "a file"])
                    try await fleet.add("third")
                    let ended = try await fleet.sweep("windows", exit: 2)
                    let results = try fleet.results()
                    #expect(results["first"]?.state == .green)
                    for name in ["second", "third"] { #expect(results[name]?.detail.hasPrefix("the group stopped: ") == true) }
                    #expect(ended.err.hasPrefix("rule codes sweep package: "))
                }

                @Test(.hang)
                func `a group without a package writes no result`() async throws {
                    let fleet = try Repositories()
                    #expect(try await fleet.sweep("windows").out == "results: \n")
                    #expect(try fleet.stage.text("work/results-g.jsonl").isEmpty)
                }

                @Test(.hang)
                func `a platform or a group that does not exist is refused before anything is written`() async throws {
                    let fleet = try Repositories()
                    let platform = try await fleet.sweep("ios,windows", exit: 2)
                    #expect(platform.err.contains("<platform> is windows, linux-default, fetch, embedded, or ios, tvos, watchos and visionos, one or some joined by commas, not ios,windows"))
                    let group = try await fleet.stage.run("sweep", "package", "windows", "h", "--work", "\(fleet.stage.root)/work", exit: 2)
                    #expect(group.err.contains("plan.json has no group h"))
                    #expect(try !fleet.stage.exists("work/logs"))
                }

                @Test(.hang)
                func `with --container the group runs in that image and ends with its code`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("docker", #"case "$1" in image) echo 'i@sha256:1' ;; run) exit 7 ;; esac"#)
                    _ = try await stage.run("sweep", "package", "embedded", "g", "--container", "i", "--seccomp", "s.json", exit: 7)
                    let ran = try stage.calls.last ?? ""
                    #expect(ran.hasPrefix("docker run --rm --security-opt seccomp=s.json "))
                    #expect(ran.hasSuffix(" --image i@sha256:1"))
                    try stage.tool("docker", #"if [ "$1" = image ]; then rmdir "$PWD"; fi"#)
                    let gone = try await stage.run(["sweep", "package", "embedded", "g", "--container", "i"], exit: 2, in: "empty")
                    #expect(gone.err.hasPrefix("rule codes sweep package: "))
                    #expect(gone.err.ranges(of: "rule codes sweep package: ").count == 1)
                }
            #endif
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Package.Run.Test {
        @Test(.hang)
        func `a library that only the Embedded build cannot build is red with its error`() async throws {
            var fleet = try Fleet.Application.Stage.Repositories()
            try await fleet.add("embedded", answers: ["dump": Self.dump((name: "P", type: "regular")), "build-2": "echo 'error: no'; exit 1"])
            try fleet.release()
            _ = try await fleet.sweep("embedded")
            let result = try fleet.results()["embedded"]
            #expect(result?.state == .red)
            #expect(result?.detail == "error: no")
        }

        @Test(
            .hang,
            arguments: [
                (file: "answers/checksum", answer: "exit 1", said: "swift package compute-checksum"),
                (file: "answers/checksum", answer: "echo 0000; exit 0", said: "0000"),
                (file: "answers/./sdk", answer: "exit 1", said: "swift sdk install"),
            ]
        )
        func `an SDK that cannot be measured, is another one, or cannot be installed leaves the package notrun`(
            file: Swift.String,
            answer: Swift.String,
            said: Swift.String
        ) async throws {
            var fleet = try Fleet.Application.Stage.Repositories()
            try await fleet.add("library", answers: ["dump": Self.dump((name: "P", type: "regular"))])
            try fleet.release()
            try fleet.stage.write(answer + "\n", to: "\(file)")
            _ = try await fleet.sweep("embedded")
            let result = try fleet.results()["library"]
            #expect(result?.state == .notrun)
            #expect(result?.detail.hasPrefix("the released toolchain could not be installed: ") == true)
            #expect(result?.detail.contains(said) == true, "\(result?.detail ?? "")")
        }

        @Test(.hang)
        func `a run that has read no compiler's version installs the released toolchain`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("[]", to: "heads.json")
            try stage.write("[]", to: "graph.json")
            try stage.write(#"{"parts": [{"id": "g", "tested": [], "members": [], "files": 0}]}"#, to: "plan.json")
            try stage.tool("curl", "exit 22")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Policy.tested.bound {
                    try Fleet.Application.Stage.enter(root)
                    var run = try Fleet.Application.Sweep.Package.Run(.init(platform: "embedded", part: "g", work: root))
                    try await run.equip(logs: root)
                    #expect(run.unequipped.hasPrefix("curl"), "\(run.unequipped)")
                }
            }
            #expect(try stage.calls.contains { $0.contains(Fleet.Shader.toolchain) })
        }
    }
#endif
