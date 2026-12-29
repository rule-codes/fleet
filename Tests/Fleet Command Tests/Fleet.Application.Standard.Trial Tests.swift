#if Command && os(Linux)
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Standard.Trial {
        @Suite(.timeLimit(.minutes(5))) struct Test {
            static let swift = """
                case "$*" in
                  build*)
                    if [ -e "$TMPDIR/unbuilt" ]; then echo 'no such module' >&2; exit 1; fi
                    while [ "$1" != --scratch-path ]; do shift; done
                    if [ -e "$TMPDIR/unwritten" ]; then exit 0; fi
                    mkdir -p "$2/out/Products/Debug-linux"
                    case "$2" in */tests) name=Nested;; *) name=Kit;; esac
                    for each in "$name Tests" Other; do cp "$TMPDIR/bin/runner" "$2/out/Products/Debug-linux/$each-test-runner"; done;;
                  *target-info*) echo "  \\"runtimeResourcePath\\": \\"$TMPDIR/lib/swift\\",";;
                  *demangle*) shift 2; for each; do echo "$each ---> ${each#\\$s}()"; done;;
                esac
                """

            static let runner = """
                case "$0 $*" in
                  *Other-test-runner*) echo Other.works;;
                  *Nested*--list-tests*) echo 'Nested_Tests.nests()';;
                  *--list-tests*) printf 'Kit_Tests.works()\\nKit_Tests.fails()\\n';;
                  *) while [ "$1" != --event-stream-output-path ]; do shift; done; cp "$TMPDIR/events" "$2"; touch "$2-1.profraw"; echo noise;;
                esac
                """

            static func entry(_ test: Swift.String, code: Swift.String = "parse") -> Swift.String {
                #"{"clauses":["section 1"],"code":["\#(code)"],"tests":["\#(test)"]}"#
            }

            static func stage(shown: Swift.String = entry("works"), document: Swift.String = "Kit Format", issue: Swift.String = "o/n#1") throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                for (name, body) in [("swift", Self.swift), ("runner", Self.runner), ("llvm-profdata", "exit 0"), ("llvm-cov", "cat \"$TMPDIR/export\""), ("gh", "echo open")] {
                    try stage.tool(name, body)
                }
                try Fleet.Application.Compose.make("\(stage.root)/lib/swift")
                try stage.write(
                    #"let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests")])"#,
                    to: "kit/Package.swift"
                )
                try stage.write("public func parse() -> Int { 1 }\npublic func idle() -> Int { 2 }\n", to: "kit/Sources/Kit/Kit.swift")
                try stage.write(
                    #"{"document":"\#(document)","list":[{"clause":"section 1","says":"a"},{"clause":"section 2","says":"b"}],"shown":[\#(shown)],"left out":[{"clauses":["section 2"],"reason":"not done yet","issue":"\#(issue)"}]}"#,
                    to: "kit/Tests/Fixtures/Standard.json"
                )
                func record(_ kind: Swift.String, _ test: Swift.String, at second: Swift.Int) -> Swift.String {
                    #"{"kind":"event","payload":{"kind":"\#(kind)","testID":"\#(test)","instant":{"absolute":\#(second)}}}"#
                }
                let tests = ["Kit_Tests.works()/Kit.swift:1:1", "Kit_Tests.fails()/Kit.swift:2:1", "Nested_Tests.nests()"]
                let ran = tests.flatMap { test in
                    [#"{"kind":"test","payload":{"kind":"function","id":"\#(test)","name":"a"}}"#, record("testStarted", test, at: 1)]
                        + (test.contains("fails") ? [record("issueRecorded", test, at: 1)] : []) + [record("testEnded", test, at: 2)]
                }
                try stage.write(ran.joined(separator: "\n"), to: "events")
                let functions = [("parse", 1, 1), ("idle", 2, 0)].map {
                    #"{"name":"$s\#($0.0)","count":\#($0.2),"filenames":["\#(stage.root)/kit/Sources/Kit/Kit.swift"],"regions":[[\#($0.1),29,\#($0.1),40,0]]}"#
                }
                try stage.write(#"{"data":[{"files":[],"functions":[\#(functions.joined(separator: ","))]}]}"#, to: "export")
                return stage
            }

            static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["standard"] + options, exit: code, in: "kit")
            }

            @Test
            func `a clause is shown when its test passed and ran its code, and the tests of each entry run alone`() async throws {
                let stage = try Self.stage()
                #expect(try await Self.run(stage, exit: 0).out == "green: Kit Format has 2 clauses: 1 shown, 0 left out, 1 not done yet; 0 findings\n")
                let ran = try stage.calls.filter { $0.hasPrefix("runner ") && $0.contains("--filter") }
                #expect(ran.count == 1)
                #expect(ran.first?.hasSuffix(#" --event-stream-version 6.3 --filter ^Kit_Tests\.works\(\)/"#) == true)
                #expect(try stage.calls.contains("gh api repos/o/n/issues/1 --jq .state"))
                #expect(try await Self.run(stage, "--build", "\(stage.root)/build", exit: 0).out.hasPrefix("green: "))
                #expect(try stage.exists("build/out/Products/Debug-linux/Kit Tests-test-runner"))
                try stage.tool("swift", Self.swift.replacing("*demangle*)", with: "*demangle*) exit 1;; none)"))
                #expect(try await Self.run(stage, exit: 0).out.hasPrefix("green: "))
            }

            @Test(arguments: [(entry("fails"), "the test \"fails\" did not pass"), (entry("works", code: "idle"), "its tests do not run idle"), (entry("none"), "no test \"none\"")])
            func `a clause whose test failed or ran other code is a finding`(shown: Swift.String, finding: Swift.String) async throws {
                let stage = try Self.stage(shown: shown)
                #expect(try await Self.run(stage, exit: 1).out == "section 1: \(finding)\nred: Kit Format has 2 clauses: 0 shown, 0 left out, 1 not done yet; 1 findings\n")
            }

            @Test
            func `the tests of the package under Tests show a clause too`() async throws {
                let stage = try Self.stage(shown: Self.entry("nests"))
                try stage.write("let package = Package(name: \"tests\")", to: "kit/Tests/Package.swift")
                #expect(try await Self.run(stage, exit: 0).out.hasPrefix("green: "))
            }

            @Test
            func `a clause left for an issue that is closed is a finding, and one whose state cannot be read stops the run`() async throws {
                let stage = try Self.stage()
                try stage.tool("gh", "echo closed")
                #expect(try await Self.run(stage, exit: 1).out.hasPrefix("section 2: \"not done yet\", but o/n#1 is closed\n"))
                try stage.tool("gh", "exit 1")
                try stage.tool("curl", "exit 1")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes standard: UNMEASURED: cannot read whether o/n#1 is open\n")
            }

            @Test
            func `the clauses of an RFC are read from its text, given or fetched`() async throws {
                let stage = try Self.stage(shown: #"{"clauses":["section 1"],"code":["parse"],"tests":["works"]}"#, document: "RFC 7")
                let text = "1. One\n\n   It parses.\n\n2. Two\n\n   It waits.\n"
                try stage.write(text, to: "kit/rfc.txt")
                let red = "the list of RFC 7 is read from the document itself: delete \"list\"\n"
                #expect(try await Self.run(stage, "--text", "rfc.txt", exit: 1).out.hasPrefix(red))
                try stage.tool("curl", "cat '\(stage.root)/kit/rfc.txt'")
                #expect(try await Self.run(stage, exit: 1).out.hasPrefix(red))
                #expect(try stage.calls.contains("curl --silent --show-error --fail --location --max-time 60 https://www.rfc-editor.org/rfc/rfc7.txt"))
                try stage.tool("curl", "echo gone >&2; exit 22")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes standard: cannot read https://www.rfc-editor.org/rfc/rfc7.txt: gone\n\n")
            }

            @Test
            func `a package without the file is not asked`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try await stage.run("standard").out == "not asked: Tests/Fixtures/Standard.json is not there\n")
                #expect(try await stage.run("standard", "--json").out == #"{"state":"not asked"}"# + "\n")
            }

            @Test
            func `tests that do not build, are not there or leave no record stop the run`() async throws {
                let stage = try Self.stage()
                func said() async throws -> Swift.String { Swift.String(try await Self.run(stage, exit: 2).err.dropFirst("rule codes standard: UNMEASURED: ".count)) }
                try stage.write("torn", to: "export")
                #expect(try await said().hasPrefix("the coverage record of the tests is no JSON: "))
                try stage.tool("llvm-cov", "echo 'no profile' >&2; exit 1")
                #expect(try await said() == "the tests gave no coverage record: no profile\n\n")
                Fleet.Application.Sweep.remove("\(stage.root)/kit/.build")
                try stage.write("", to: "unwritten")
                #expect(try await said() == "the build wrote no test runner; the tests of a clause are run on Linux\n")
                try stage.write("", to: "unbuilt")
                #expect(try await said() == "the tests do not build:\nno such module\n\n")
            }
        }
    }
#endif
