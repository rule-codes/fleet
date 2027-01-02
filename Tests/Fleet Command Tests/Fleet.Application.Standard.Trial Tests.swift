#if Command && os(Linux)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Standard.Trial {
        @Suite(.instance, .hang) struct Test {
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
                  *--list-tests*)
                    case "$0" in *Nested*) echo 'Nested_Tests.nests()';; *) printf 'Kit_Tests.works()\\nKit_Tests.fails()\\n';; esac
                    while [ "$1" != --event-stream-output-path ]; do shift; done; cp "$TMPDIR/tags" "$2";;
                  *) while [ "$1" != --event-stream-output-path ]; do shift; done; cp "$TMPDIR/events" "$2"; touch "$2-1.profraw"; echo noise;;
                esac
                """

            static let given = ["--text", "rfc.txt", "--inventory", "../inventory.json"]

            static let later = #"{"what":["section 2"],"reason":"not done yet","detail":"o/n#1"}"#

            static func stage(
                naming test: Swift.String = "Kit_Tests.works()/Kit.swift:1:1",
                excludes: Swift.String = #"{"what":["section 2","the rest"],"reason":"advice","detail":"It waits."}"#,
                name: Swift.String = "ietf-rfc-7"
            ) throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                for (name, body) in [("swift", Self.swift), ("runner", Self.runner), ("llvm-profdata", "exit 0"), ("llvm-cov", "cat \"$TMPDIR/export\""), ("gh", "echo open")] {
                    try stage.tool(name, body)
                }
                try Fleet.Application.Compose.make("\(stage.root)/lib/swift")
                try stage.write(
                    #"let package = Package(name: "\#(name)", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests")])"#,
                    to: "kit/Package.swift"
                )
                try stage.write("public func parse() -> Int { 1 }\npublic func idle() -> Int { 2 }\n", to: "kit/Sources/Kit/Kit.swift")
                try stage.write("extension Tag {\n    @Tag static var `section 1`: Self\n}\n", to: "kit/Tests/Kit Tests/Tag.swift")
                try stage.write("1. One\n\n   It parses.\n\n2. Two\n\n   It waits.\n", to: "kit/rfc.txt")
                try stage.write(
                    #"{"placement":[{"repository":"rule-codes/\#(name)","class":"standard","excludes":[\#(excludes)]},{"repository":"rule-forks/\#(name)"}]}"#,
                    to: "inventory.json"
                )
                let tags = [(test, "\"section 1\",\"slow\""), ("Kit_Tests.idles()/Kit.swift:3:1", "")].map { test, tags in
                    #"{"kind":"test","payload":{"kind":"function","id":"\#(test)","name":"a","tags":[\#(tags)]}}"#
                }
                try stage.write(tags.joined(separator: "\n"), to: "tags")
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

            static func run(_ stage: Fleet.Application.Stage, _ options: [Swift.String] = given, exit code: Swift.Int32) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["standard"] + options, exit: code, in: "kit")
            }

            @Test
            func `a clause is shown when its test passed and ran its code, and the tests of each entry run alone`() async throws {
                let stage = try Self.stage(excludes: Self.later)
                #expect(try await Self.run(stage, exit: 0).out == "green: RFC 7 has 2 clauses: 1 shown, 0 left out, 1 not done yet; 0 findings\n")
                let ran = try stage.calls.filter { $0.hasPrefix("runner ") && $0.contains("--filter") }
                #expect(ran.count == 1)
                #expect(ran.first?.hasSuffix(#" --event-stream-version 6.3 --filter ^Kit_Tests\.works\(\)/"#) == true)
                #expect(try stage.calls.contains("gh api repos/o/n/issues/1 --jq .state"))
                #expect(try await Self.run(stage, Self.given + ["--build", "\(stage.root)/build"], exit: 0).out.hasPrefix("green: "))
                #expect(try stage.exists("build/out/Products/Debug-linux/Kit Tests-test-runner"))
                try stage.tool("swift", Self.swift.replacing("*demangle*)", with: "*demangle*) exit 1;; none)"))
                #expect(try await Self.run(stage, exit: 2).err == "rule codes standard: UNMEASURED: swift demangle named none of the functions the tests ran\n")
            }

            @Test
            func `a clause whose test failed is a finding`() async throws {
                let stage = try Self.stage(naming: "Kit_Tests.fails()/Kit.swift:2:1")
                #expect(
                    try await Self.run(stage, exit: 1).out
                        == "section 1: the test \"Kit_Tests.fails()\" did not pass\nred: RFC 7 has 2 clauses: 0 shown, 1 left out, 0 not done yet; 1 findings\n"
                )
            }

            @Test
            func `the tests of the package under Tests show a clause too`() async throws {
                let stage = try Self.stage(naming: "Nested_Tests.nests()")
                try stage.write("let package = Package(name: \"tests\")", to: "kit/Tests/Package.swift")
                #expect(try await Self.run(stage, exit: 0).out.hasPrefix("green: "))
            }

            @Test
            func `a clause left for an issue that is closed is a finding, and one whose state cannot be read stops the run`() async throws {
                let stage = try Self.stage(excludes: Self.later)
                try stage.tool("gh", "echo closed")
                #expect(try await Self.run(stage, exit: 1).out.hasPrefix("section 2: \"not done yet\", but o/n#1 is closed\n"))
                try stage.tool("gh", "exit 1")
                try stage.tool("curl", "exit 1")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes standard: UNMEASURED: cannot read whether o/n#1 is open\n")
            }

            @Test
            func `the clauses of an RFC are fetched where no text is given`() async throws {
                let stage = try Self.stage()
                let fetched = ["--inventory", "../inventory.json"]
                try stage.tool("curl", "cat '\(stage.root)/kit/rfc.txt'")
                #expect(try await Self.run(stage, fetched, exit: 0).out.hasPrefix("green: RFC 7 has 2 clauses: "))
                #expect(try stage.calls.contains("curl --silent --show-error --fail --location --max-time 60 https://www.rfc-editor.org/rfc/rfc7.txt"))
                try stage.tool("curl", "echo gone >&2; exit 22")
                #expect(try await Self.run(stage, fetched, exit: 2).err == "rule codes standard: cannot read https://www.rfc-editor.org/rfc/rfc7.txt: gone\n\n")
            }

            @Test
            func `a clause that a test names is shown by the code the test runs, and the inventory says what is left out`() async throws {
                let stage = try Self.stage()
                let green = "green: RFC 7 has 2 clauses: 1 shown, 1 left out, 0 not done yet; 0 findings\n"
                #expect(try await stage.run(["standard"] + Self.given, in: "kit").out == green)
                let ran = try stage.calls.filter { $0.hasPrefix("runner ") && $0.contains("--filter") }
                #expect(ran.map { $0.hasSuffix(#" --filter ^Kit_Tests\.works\(\)/"#) } == [true])
                #expect(try await stage.run(["standard", "--repository", "rule-codes/ietf-rfc-7"] + Self.given, in: "kit").out == green)
                try stage.write(try stage.text("export").replacing(#""count":1"#, with: #""count":0"#), to: "export")
                #expect(
                    try await stage.run(["standard"] + Self.given, exit: 1, in: "kit").out
                        == "section 1: its tests run no public code of the package\nred: RFC 7 has 2 clauses: 0 shown, 1 left out, 0 not done yet; 1 findings\n"
                )
            }

            @Test
            func `a clause nobody names, a tag of no clause of the document and a repository without a row are said`() async throws {
                let stage = try Self.stage(excludes: #"{"what":["section 3"],"reason":"no time","detail":""}"#)
                let said = try await stage.run(["standard"] + Self.given, exit: 1, in: "kit").out
                #expect(said.contains("section 3: the document has no such clause\n"))
                #expect(said.contains("section 3: \"no time\" is no reason; "))
                #expect(said.contains("section 2 (Two): neither shown nor left out\n"))
                let absent = try await stage.run(["standard", "--repository", "rule-codes/gone"] + Self.given, exit: 2, in: "kit")
                #expect(absent.err.contains("../inventory.json has no entry for rule-codes/gone; "))
                #expect(try await stage.run(["standard", "--repository", "gone"] + Self.given, exit: 2, in: "kit").err.contains("give --repository owner/name"))
                try stage.write(#"{"placement":[]}"#, to: "inventory.json")
                #expect(try await stage.run(["standard"] + Self.given, exit: 2, in: "kit").err.contains("the inventory holds 0 repositories named \"ietf-rfc-7\": give --repository"))
            }

            @Test
            func `--list prints every clause and sentence of the document the package is named after`() async throws {
                let listed = try Self.stage()
                try listed.write("1. One\n\n   A reader MUST stop.\n\n2. Two\n\n   It waits.\n", to: "kit/rfc.txt")
                let out = try await listed.run(["standard", "--list"] + Self.given, in: "kit").out
                #expect(out.hasPrefix("section 1: One\nsection 2: Two\n"))
                #expect(out.hasSuffix("RFC 7 has 2 sections, 0 rules and 1 sentences\n"))
                let named = try Self.stage()
                let json = try await named.run(["standard", "--list", "--json"] + Self.given, in: "kit").out
                #expect(json.hasPrefix(#"{"clause":"section 1","says":"One"}"# + "\n"))
                #expect(json.hasSuffix(#"{"document":"RFC 7","sections":2,"rules":0,"sentences":0}"# + "\n"))
            }

            @Test
            func `a document whose text cannot be read is said to be, and nothing is built or judged`() async throws {
                let stage = try Self.stage(name: "iso-7")
                let said = "not judged: the text of the document of iso-7 cannot be read\n"
                #expect(try await Self.run(stage, exit: 0).out == said)
                #expect(try await Self.run(stage, ["--list"] + Self.given, exit: 0).out == said)
                #expect(try await Self.run(stage, ["--json"] + Self.given, exit: 0).out == #"{"document":"iso-7","state":"not judged"}"# + "\n")
                #expect(try !stage.calls.contains { $0.hasPrefix("swift build") || $0.hasPrefix("curl") })
            }

            @Test
            func `the clauses of the HTML standard are read from its source, and a chapter leaves out what no test names`() async throws {
                let stage = try Self.stage(excludes: #"{"what":["chapter two"],"reason":"on purpose","detail":"It waits."}"#, name: "whatwg-html")
                try stage.write("extension Tag {\n    @Tag static var `section one`: Self\n}\n", to: "kit/Tests/Kit Tests/Tag.swift")
                try stage.write(try stage.text("tags").replacing("section 1", with: "section one"), to: "tags")
                try stage.write("<h2>One</h2><p>It parses.</p><h2>Two</h2><h3>Three</h3><p>It waits.</p>", to: "source")
                try stage.tool("curl", "cat '\(stage.root)/source'")
                let fetched = ["--inventory", "../inventory.json"]
                #expect(try await Self.run(stage, fetched, exit: 0).out == "green: WHATWG HTML has 2 clauses: 1 shown, 1 left out, 0 not done yet; 0 findings\n")
                #expect(try stage.calls.contains("curl --silent --show-error --fail --location --max-time 60 https://raw.githubusercontent.com/whatwg/html/main/source"))
            }

            @Test
            func `a manifest without a name has no repository to be found by`() async throws {
                let stage = try Self.stage()
                try stage.write("let package = Package(targets: [])", to: "kit/Package.swift")
                #expect(try await stage.run(["standard"] + Self.given, exit: 2, in: "kit").err.contains("the inventory holds 0 repositories named \"\""))
            }

            @Test
            func `only the record of a test function with its tags names a test, by its identifier without the place`() throws {
                let records = [
                    #"{"kind":"test","payload":{"kind":"function","id":"Kit.works()/Kit.swift:1:1","tags":["a"]}}"#,
                    #"{"kind":"test","payload":{"kind":"function","id":"nameless","tags":["b"]}}"#,
                    #"{"kind":"test","payload":{"kind":"function","id":"Kit.untagged()"}}"#,
                    #"{"kind":"test","payload":{"kind":"suite","id":"Kit","tags":["c"]}}"#,
                ]
                let tagged = Fleet.Application.Standard.Trial.tagged(try records.map { try JSON.parse($0) })
                #expect(tagged.map(\.id) == ["Kit.works()", "nameless"])
                #expect(tagged.map(\.tags) == [["a"], ["b"]])
            }

            @Test
            func `a package whose tests name no clause is not asked`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try await stage.run("standard").out == "not asked: no test names a clause\n")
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
