#if Command
    import File_System
    import Git
    import JSON
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Composition

    enum `Fleet.Composition Tests` {}

    extension `Fleet.Composition Tests` {
        @Suite(.instance) struct Test {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
            @Suite struct Integration {}
        }

        static func optics(
            macOS: Swift.UInt = 26,
            extra: [Package.Manifest.Target] = [],
            traits: [Package.Manifest.Trait] = [.init(name: "default"), .init(name: "Macro")]
        ) -> Fleet.Composition.Member {
            .init(
                name: "optics",
                checkout: File.Directory("/checkouts/optics"),
                entries: ["Package.swift", "Package.resolved", "Sources", "Tests", ".git", ".build", "README.md"],
                manifest: .init(
                    name: "optics",
                    toolsVersion: .init(major: 6, minor: 4, patch: 0),
                    products: [
                        .init(name: "Lens", kind: .library(.automatic), targets: ["Lens"]),
                        .init(name: "optics", kind: .executable, targets: ["Lens CLI"]),
                        .init(name: "Lens Interposition", kind: .library(.dynamic), targets: ["Lens Interposition"]),
                    ],
                    targets: [
                        .init(name: "Lens", kind: .regular, dependencies: [.target(name: "Lens Macro")]),
                        .init(name: "Lens Macro", kind: .macro, path: "Macros/Lens"),
                        .init(name: "lens-tool", kind: .executable),
                        .init(name: "Lens CLI", kind: .executable),
                        .init(name: "Lens Interposition", kind: .regular),
                        .init(name: "Lens Tests", kind: .test, dependencies: [.target(name: "Lens")]),
                        .init(name: "Shared Tests", kind: .test, dependencies: [.target(name: "Lens"), .byName("Lens Macro")]),
                        .init(name: "Tool Tests", kind: .test, dependencies: [.target(name: "lens-tool")]),
                    ] + extra,
                    platforms: [.init(platform: .macOS, version: .init(major: .init(macOS), minor: 0))],
                    traits: traits
                )
            )
        }

        static func prisms(
            tools: Version.Tools = .init(major: 6, minor: 4, patch: 0),
            tests: Swift.Bool = true,
            depending names: [Swift.String] = []
        )
            -> Fleet.Composition.Member
        {
            .init(
                name: "prisms",
                checkout: File.Directory("/checkouts/prisms"),
                entries: ["Package.swift", "Sources", "Tests"],
                manifest: .init(
                    name: "prisms",
                    toolsVersion: tools,
                    dependencies: names.map { .init(source: .fileSystem(identity: .init($0), path: "/checkouts/\($0)")) },
                    targets: [.init(name: "Prism", kind: .regular)]
                        + (tests ? [.init(name: "Shared Tests", kind: .test, dependencies: [.target(name: "Prism")])] : []),
                    platforms: [.init(platform: .macOS, version: .init(major: 27, minor: 0))]
                )
            )
        }
    }

    extension `Fleet.Composition Tests`.Test.Unit {
        @Test func `a fork is composed with its default traits, any other member with every trait it declares`() throws {
            var member = `Fleet.Composition Tests`.optics()
            let every = ".package(path: \"packages/optics\", traits: [.defaults, \"Macro\"]),"
            #expect(try Fleet.Composition([member]).manifest(name: "fleet").contains(every))
            member.forked = true
            let manifest = try Fleet.Composition([member]).manifest(name: "fleet")
            #expect(manifest.contains(".package(path: \"packages/optics\"),"))
            #expect(!manifest.contains("\"Macro\""))
        }

        @Test func `a member with no target leaves the composition as empty`() throws {
            let retired = Fleet.Composition.Member(
                name: "retired",
                checkout: File.Directory("/checkouts/retired"),
                entries: ["Package.swift"],
                manifest: .init(name: "retired", toolsVersion: .init(major: 6, minor: 4, patch: 0))
            )
            let composition = try Fleet.Composition([retired, `Fleet.Composition Tests`.prisms()])
            #expect(composition.members.map(\.name) == ["prisms"])
            #expect(composition.departures == [.init(member: "retired", state: .empty, detail: "it declares no target")])
            #expect(!Fleet.Composition.Result.State.empty.failed)
        }

        @Test func `the tests kept, none left out, and the macro that needs a twin`() {
            let member = `Fleet.Composition Tests`.optics()
            #expect(member.hasSources)
            #expect(member.tests.map(\.name) == ["Lens Tests", "Shared Tests", "Tool Tests"])
            #expect(member.omitted.isEmpty)
            #expect(member.twins.map(\.name) == ["Lens Macro", "lens-tool"])
        }

        @Test func `the executables are the declared products and one for each executable target in none`() {
            let member = `Fleet.Composition Tests`.optics()
            #expect(member.executables == ["lens-tool", "optics"])
            #expect(`Fleet.Composition Tests`.prisms().executables.isEmpty)
        }

        @Test func `the root package depends on a member's executables for its sources and for its tests`() throws {
            let composition = try Fleet.Composition([
                `Fleet.Composition Tests`.prisms(), `Fleet.Composition Tests`.optics(),
            ])
            let manifest = composition.manifest(name: "fleet")
            let tool = "                .product(name: \"lens-tool\", package: \"optics\"),\n"
            let declared = "                .product(name: \"optics\", package: \"optics\"),\n"
            let sources = "                .product(name: \"optics (sources)\", package: \"optics\"),\n"
            let tests = "                .product(name: \"optics (tests)\", package: \"optics\"),\n"
            #expect(manifest.contains(sources + tool + declared))
            #expect(manifest.contains(tests + tool + declared))
            #expect(!manifest.contains("\"Lens CLI\""))
        }

        @Test func `the addition gives an executable target a product and takes it out of a test's dependencies`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let addition = try Fleet.Composition([optics]).addition(to: optics)
            #expect(addition.contains("let executables: [Swift.String] = [\"lens-tool\", \"optics\"]"))
            #expect(addition.contains("package.products.append(.executable(name: executable, targets: [executable]))"))
            #expect(addition.contains("if !programs.contains(local) { dependencies.append(dependency) }"))
        }

        @Test func `a test imports a program by the twin that has its sources, its entry point renamed`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let addition = try Fleet.Composition([optics]).addition(to: optics)
            #expect(
                addition.contains(
                    "\"lens-tool\": (\"lens-tool-testable\", \"lens_tool=lens_tool_testable\", \"lens_tool_testable_main\")"
                )
            )
            #expect(addition.contains("where target.type == .macro || target.type == .executable {"))
        }

        @Test func `a program with a main file gets no twin, for the twin would be a program too`() throws {
            let root = "/tmp/rule-composition-main-\(Swift.UInt64.random(in: .min ... .max))"
            defer {
                do { try File.System.Delete.delete(at: File.Path("\(root)"), contents: .deleted) } catch {}
            }
            for (folder, file) in [("Sources/Lens CLI", "main.swift"), ("Sources/lens-tool", "Tool.swift")] {
                try File.Directory(File.Path("\(root)/\(folder)")).create.recursive()
                try File(File.Path("\(root)/\(folder)/\(file)")).write.atomic("")
            }
            var member = `Fleet.Composition Tests`.optics(
                extra: [.init(name: "Cli Tests", kind: .test, dependencies: [.target(name: "Lens CLI")])]
            )
            member.checkout = File.Directory(try File.Path(root))
            #expect(member.twins.map(\.name) == ["Lens Macro", "lens-tool"])
        }

        @Test func `a test target is compiled for the macOS the testing libraries run on, where the package states a lower one`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let raised = "apple-macosx14.0\"], .when(platforms: [.macOS])))"
            let older = `Fleet.Composition Tests`.optics(macOS: 12)
            let testing: Version.Tools = .init(major: 14, minor: 0)
            let addition = try Fleet.Composition([older], testing: testing).addition(to: older)
            #expect(addition.contains(raised))
            #expect(addition.contains("[\"-Xfrontend\", \"-target\", \"-Xfrontend\", \""))
            #expect(!(try Fleet.Composition([optics], testing: testing).addition(to: optics).contains("-target")))
            #expect(!(try Fleet.Composition([older]).addition(to: older).contains("-target")))
        }

        @Test func `the lowest macOS of a binary is read from what vtool prints, of the macOS build alone`() {
            let shown = """
                XCTest (architecture arm64):
                Load command 8
                      cmd LC_BUILD_VERSION
                 platform IOS
                    minos 17.0
                Load command 9
                      cmd LC_BUILD_VERSION
                 platform MACOS
                    minos 14.0
                      sdk 27.0
                """
            #expect(Fleet.Composition.minimum(inBuildCommands: shown) == .init(major: 14, minor: 0))
            #expect(Fleet.Composition.minimum(inBuildCommands: "platform IOS\nminos 17.0\n") == nil)
            #expect(Fleet.Composition.minimum(inBuildCommands: "platform MACOS\nminos 27\n") == .init(major: 27, minor: 0))
            #expect(Fleet.Composition.minimum(inBuildCommands: "platform MACOS\nminos 14.4.1\n") == .init(major: 14, minor: 4))
            #expect(Fleet.Composition.minimum(inBuildCommands: "platform MACOS\nminos 14.x\n") == .init(major: 14, minor: 0))
            #expect(Fleet.Composition.minimum(inBuildCommands: "platform MACOS\nminos x\n") == nil)
        }

        @Test func `the checkout's files are linked, but not its manifest or what SwiftPM and Git keep`() {
            let member = `Fleet.Composition Tests`.optics()
            #expect(member.manifests == ["Package.swift"])
            #expect(member.linked == ["README.md", "Sources", "Tests"])
        }

        @Test func `a target's module is its name with every other character as an underscore`() {
            #expect(Fleet.Composition.Member.module(of: "Lens Macro-testable") == "Lens_Macro_testable")
            #expect(Fleet.Composition.Member.module(of: "3D-Tests") == "_D_Tests")
        }

        @Test func `the root package names every member by path and has one test target for each`() throws {
            let composition = try Fleet.Composition([
                `Fleet.Composition Tests`.prisms(), `Fleet.Composition Tests`.optics(),
            ])
            let manifest = composition.manifest(name: "fleet")
            #expect(manifest.hasPrefix("// swift-tools-version: 6.4.0\n\(Fleet.Composition.mark)\n"))
            #expect(manifest.contains("name: \"fleet\""))
            #expect(manifest.contains(".macOS(\"27.0\")"))
            #expect(manifest.contains(".package(path: \"packages/optics\", traits: [.defaults, \"Macro\"])"))
            #expect(manifest.contains(".package(path: \"packages/prisms\")"))
            #expect(manifest.contains(".product(name: \"optics (sources)\", package: \"optics\")"))
            #expect(manifest.contains("name: \"optics-composed\""))
            #expect(manifest.contains(".product(name: \"prisms (tests)\", package: \"prisms\")"))
            #expect(manifest.contains("path: \"Tests/prisms\""))
        }

        @Test func `a member's test target has no dot, which swift test would take for an extension`() throws {
            var member = `Fleet.Composition Tests`.optics()
            member.name = "optics.swift"
            #expect(member.suite == "optics-swift-composed")
            #expect(try Fleet.Composition([member]).manifest(name: "fleet").contains("name: \"optics-swift-composed\""))
        }

        @Test func `the addition to a manifest names the members, the test left out and the twin`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let composition = try Fleet.Composition([optics, `Fleet.Composition Tests`.prisms()])
            let addition = composition.addition(to: optics)
            #expect(addition.contains("let members: Swift.Set<Swift.String> = [\"optics\", \"prisms\"]"))
            #expect(addition.contains("let omitted: Swift.Set<Swift.String> = []"))
            #expect(
                addition.contains(
                    "\"Lens Macro\": (\"Lens Macro-testable\", \"Lens_Macro=Lens_Macro_testable\", \"Lens_Macro_testable_main\")"
                )
            )
            #expect(addition.contains("let renamed: Swift.Set<Swift.String> = [\"Shared Tests\"]"))
            #expect(addition.contains("renamed.contains(target.name) ? \"optics-\" + target.name : target.name"))
            #expect(addition.contains("traits: traits(of: dependency, on: name)"))
            #expect(addition.contains("// Everything above this line is the manifest of /checkouts/optics."))
        }

        @Test func `a member's default traits are asked for by name`() throws {
            let prisms = `Fleet.Composition Tests`.prisms()
            let plain = `Fleet.Composition Tests`.optics()
            #expect(try Fleet.Composition([plain, prisms]).addition(to: prisms).contains("let defaults: [Swift.String: [Swift.String]] = [\n        :\n    ]"))
            let optics = `Fleet.Composition Tests`.optics(
                traits: [.init(name: "default", enabledTraits: ["Macro", "Color"]), .init(name: "Color"), .init(name: "Macro")]
            )
            #expect(try Fleet.Composition([optics, prisms]).addition(to: prisms).contains("        \"optics\": [\"Color\", \"Macro\"],\n"))
        }

        @Test(arguments: ["optics", "groue-grdb.swift"])
        func `no name the composition gives a target adds a character that a URL encodes`(member: Swift.String) {
            let name = Package.Name(_unchecked: member)
            let names = [
                Fleet.Composition.Member.suite(of: name), Fleet.Composition.Member.twin(of: "Macro"),
                Fleet.Composition.Member.renamed("Tests", of: name),
            ]
            for name in names { #expect("\(name)".allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-._".contains($0)) }, "\(name)") }
        }

        @Test func `a member's test modules are its test targets' modules, renamed where another member has the name`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let composition = try Fleet.Composition([optics, `Fleet.Composition Tests`.prisms()])
            #expect(composition.modules(of: optics) == ["Lens_Tests", "Tool_Tests", "optics_Shared_Tests"])
            #expect(try Fleet.Composition([optics]).modules(of: optics) == ["Lens_Tests", "Shared_Tests", "Tool_Tests"])
        }

        @Test func `a result is one line of JSON with the keys the sweep's record reads`() throws {
            let result = Fleet.Composition.Result(
                name: "optics",
                sha: Git.Object.ID(rawValue: "0123abcd00000000000000000000000000000000"),
                platform: "linux",
                state: .red,
                detail: "a test fails: \"x\"",
                tests: 12
            )
            let line = try Fleet.Composition.Result.serialize(result).serialize()
            #expect(line == #"{"name":"optics","sha":"0123abcd00000000000000000000000000000000","platform":"linux","state":"red","detail":"a test fails: \"x\"","tests":12}"#)
            #expect(try Fleet.Composition.Result.deserialize(JSON.parse(line)) == result)
            var untested = result
            untested.tests = nil
            #expect(try Fleet.Composition.Result.serialize(untested).serialize().hasSuffix(#""tests":null}"#))
        }

        @Test func `the number of tests adds Swift Testing's last count and XCTest's`() {
            let log = """
                Test Suite 'Lens Tests' passed.
                \u{1B}[1mExecuted 3 tests\u{1B}[0m, with 0 failures (0 unexpected) in 0.01 seconds
                Executed 5 tests, with 0 failures (0 unexpected) in 0.02 seconds
                ✔ Test run with 12 tests in 4 suites passed after 0.5 seconds.
                """
            #expect(Fleet.Composition.Log.tests(in: log) == 17)
            #expect(Fleet.Composition.Log.tests(in: "Building for debugging...") == nil)
        }

        @Test func `XCTest's count is the sum of each runner's whole count`() {
            let log = """
                Test Suite 'Selected tests' started at 2026-12-11 17:15:20.735
                Test Suite 'Lens Tests' passed at 2026-12-11 17:15:20.736
                \tExecuted 4 tests, with 0 failures (0 unexpected) in 0.0 (0.0) seconds
                Test Suite 'Selected tests' passed at 2026-12-11 17:15:20.736
                \t Executed 4 tests, with 0 failures (0 unexpected) in 0.0 (0.0) seconds
                Test Suite 'All tests' failed at 2026-12-11 17:15:20.744
                \t Executed 3 tests, with 1 failure (0 unexpected) in 0.0 (0.0) seconds
                Test Suite 'Selected tests' passed at 2026-12-11 17:15:20.745
                \t Executed 0 tests, with 0 failures (0 unexpected) in 0.0 (0.0) seconds
                ✔ Test run with 6 tests in 2 suites passed after 2.759 seconds.
                """
            #expect(Fleet.Composition.Log.tests(in: log) == 13)
        }

        @Test func `a run failed when Swift Testing or XCTest says so, whatever its status`() {
            #expect(Fleet.Composition.Log.failed(in: "􀢄  Test run with 64 tests in 64 suites failed after 11.666 seconds with 48 issues."))
            #expect(Fleet.Composition.Log.failed(in: "\t Executed 3 tests, with 1 failure (0 unexpected) in 0.1 (0.1) seconds"))
            #expect(!Fleet.Composition.Log.failed(in: "􁁛  Test run with 2 tests in 2 suites passed after 0.001 seconds."))
            #expect(!Fleet.Composition.Log.failed(in: "\t Executed 0 tests, with 0 failures (0 unexpected) in 0.000 (0.006) seconds"))
        }

        @Test func `the first failure starts at the member's directory`() {
            let log = """
                ✔ Test a() passed.
                /work/composed/packages/optics/Tests/Lens Tests/Lens.swift:3:5: error: x is 1
                ✘ Test b() failed.
                """
            #expect(Fleet.Composition.Log.failure(in: log) == "optics/Tests/Lens Tests/Lens.swift:3:5: error: x is 1")
            #expect(Fleet.Composition.Log.failure(in: "✔ Test a() passed.") == nil)
        }

        @Test func `colour and link escapes are taken out`() {
            let text = "\u{1B}[1;31merror:\u{1B}[0m see \u{1B}]8;;https://example.com\u{1B}\\here\u{1B}]8;;\u{1B}\\."
            #expect(Fleet.Composition.Log.plain(text) == "error: see here.")
        }

        @Test func `red, not built and not run fail a run; green, excepted and empty do not`() {
            let failing = Fleet.Composition.Result.State.allCases.filter(\.failed)
            #expect(failing == [.red, .notbuilt, .notrun])
        }
        @Test func `a compiler's error is the first of its member, in its sources or its tests`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let composition = try Fleet.Composition([optics, `Fleet.Composition Tests`.prisms()])
            let output = """
                [3/9] Compiling Lens Lens.swift
                /fleet/composed/packages/optics/Tests/Lens Tests/Lens.swift:3:5: error: cannot find 'x' in scope
                /fleet/composed/packages/optics/Sources/Lens/Lens.swift:9:1: error: expected '}'
                /checkouts/prisms/Sources/Prism/Prism.swift:12:7: \u{1B}[1;31merror: \u{1B}[0mtype 'P' has no member 'q'
                /elsewhere/Other.swift:1:1: error: not a member's file
                """
            let failures = composition.failures(in: output, root: "/fleet/composed")
            #expect(
                failures == [
                    .init(member: "optics", inTests: true, message: "optics/Tests/Lens Tests/Lens.swift:3:5: error: cannot find 'x' in scope"),
                    .init(member: "prisms", inTests: false, message: "prisms/Sources/Prism/Prism.swift:12:7: error: type 'P' has no member 'q'"),
                ]
            )
        }

        @Test func `a log of Windows, whose lines end with two carriage returns, is counted line by line`() {
            let log = "\t Executed 0 tests, with 0 failures (0 unexpected) in 0.0 (0.0) seconds\r\r\n\u{221A} Test run with 2 tests in 1 suite passed after 0.001 seconds.\r\r\n"
            #expect(Fleet.Composition.Log.tests(in: log) == 2)
            #expect(Fleet.Composition.Log.plain("a\r\nb\r\r\nc") == "a\nb\nc")
        }

        @Test func `an error that Xcode writes before its file is of the member too`() throws {
            let composition = try Fleet.Composition([`Fleet.Composition Tests`.optics(), `Fleet.Composition Tests`.prisms()])
            let output = """
                error: clang dependency scanning failure:
                error: /checkouts/prisms/Sources/Prism/Prism.swift:3:12 unable to resolve module dependency: 'Glibc'
                error: /elsewhere/Other.swift:1:1 not a member's file
                error: /checkouts/prisms/Sources/Prism/Prism.swift names no line
                """
            #expect(
                composition.failures(in: output, root: "/fleet/composed") == [
                    .init(member: "prisms", inTests: false, message: "prisms/Sources/Prism/Prism.swift:3:12: error: unable to resolve module dependency: 'Glibc'")
                ]
            )
        }

        @Test func `a compiler that crashes names the member of the first file it compiled`() throws {
            let composition = try Fleet.Composition([`Fleet.Composition Tests`.optics(), `Fleet.Composition Tests`.prisms()])
            let output = """
                Assertion failed: (F && "cannot deserialize shared function"), function deserializeAndPushToWorklist at Linker.cpp:88.
                Stack dump:
                0.\tProgram arguments: /usr/bin/swift-frontend -frontend -c "/checkouts/optics/Tests/Lens Tests/Lens.swift" -I /checkouts/prisms/Sources -module-name Lens_Tests
                Failed frontend command:
                /usr/bin/swift-frontend -frontend -c -primary-file /checkouts/prisms/Sources/Prism\\ Kit/Prism.swift -I /checkouts/optics
                *** Program crashed: Aborted at 0x00007c4ff8cf3a8d ***
                error: Build failed
                """
            #expect(
                composition.failures(in: output, root: "/fleet/composed") == [
                    .init(
                        member: "optics",
                        inTests: true,
                        message:
                            "the compiler crashed on optics/Tests/Lens Tests/Lens.swift: Assertion failed: (F && \"cannot deserialize shared function\"), function deserializeAndPushToWorklist at Linker.cpp:88."
                    ),
                    .init(
                        member: "prisms",
                        inTests: false,
                        message: "the compiler crashed on prisms/Sources/Prism Kit/Prism.swift: Program crashed: Aborted at 0x00007c4ff8cf3a8d ***"
                    ),
                ]
            )
        }

        @Test func `a file of a macro's twin is one of the tests`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let composition = try Fleet.Composition([optics])
            let output = "/fleet/composed/packages/optics/.compose/Lens Macro/Lens.swift:1:1: error: x"
            #expect(composition.failures(in: output, root: "/fleet/composed").map(\.inTests) == [true])
        }

        @Test func `the dependents of a member are those that reach it through other members`() {
            let optics = `Fleet.Composition Tests`.optics()
            let prisms = `Fleet.Composition Tests`.prisms(depending: ["optics"])
            var lenses = `Fleet.Composition Tests`.prisms(depending: ["prisms"])
            lenses.name = "lenses"
            let members = [optics, prisms, lenses]
            #expect(Fleet.Composition.dependents(of: ["optics"], among: members) == ["lenses", "prisms"])
            #expect(Fleet.Composition.dependents(of: ["lenses"], among: members).isEmpty)
        }
        static func graph(_ edges: [Swift.String: [Swift.String]]) -> [Fleet.Composition.Member] {
            edges.keys.sorted().map { name in
                var member = `Fleet.Composition Tests`.prisms(depending: edges[name] ?? [])
                member.name = .init(_unchecked: name)
                return member
            }
        }
        @Test func `members with no loop have none, and each layer follows the one it depends on`() {
            let members = Self.graph(["a": [], "b": ["a"], "c": ["a", "b", "outside"]])
            #expect(Fleet.Composition.loops(among: members).isEmpty)
            #expect(Fleet.Composition.layers(of: members) == [["a"], ["b"], ["c"]])
        }
        @Test func `every loop is named with one shortest way round it, and a member above a loop is not in it`() {
            let members = Self.graph([
                "a": ["b"], "b": ["c", "a"], "c": ["a"],
                "x": ["y"], "y": ["x"],
                "top": ["a", "x"], "base": [],
            ])
            let loops = Fleet.Composition.loops(among: members)
            #expect(loops.map(\.members) == [["a", "b", "c"], ["x", "y"]])
            #expect(loops.map(\.cycle) == [["a", "b", "a"], ["x", "y", "x"]])
            #expect(loops[0].line == "3 packages: a → b → a")
        }
        @Test func `a loop lies in one layer after what it depends on, and what depends on it comes after`() {
            let members = Self.graph(["base": [], "a": ["b", "base"], "b": ["a"], "top": ["a"]])
            #expect(Fleet.Composition.layers(of: members) == [["base"], ["a", "b"], ["top"]])
        }
        @Test func `a loop that only a test target closes is a loop`() {
            let lower = Fleet.Composition.Member(
                name: "lower",
                checkout: File.Directory("/checkouts/lower"),
                entries: ["Package.swift", "Sources", "Tests"],
                manifest: .init(
                    name: "lower",
                    toolsVersion: .init(major: 6, minor: 4, patch: 0),
                    dependencies: [.init(source: .fileSystem(identity: .init("upper"), path: "/checkouts/upper"))],
                    targets: [
                        .init(name: "Lower", kind: .regular),
                        .init(
                            name: "Lower Tests",
                            kind: .test,
                            dependencies: [.target(name: "Lower"), .product(name: "Upper", package: "upper")]
                        ),
                    ]
                )
            )
            var upper = `Fleet.Composition Tests`.prisms(depending: ["lower"])
            upper.name = "upper"
            #expect(Fleet.Composition.loops(among: [lower, upper]).map(\.members) == [["lower", "upper"]])
        }
        @Test func `a repository that a member takes from its address and no member has is absent`() {
            let remotes: [Package.Name: Swift.Set<Swift.String>] = [
                "optics": ["prisms", "colour"],
                "prisms": ["colour"],
            ]
            #expect(Fleet.Composition.absences(of: remotes) == [.init(name: "colour", users: ["optics", "prisms"])])
            #expect(Fleet.Composition.absences(of: remotes.merging(["colour": []]) { first, _ in first }).isEmpty)
        }

        @Test func `the repositories a manifest names by address are those of the organization, with or without .git`() {
            let manifest = """
                .package(url: "https://github.com/rule-codes/Optics.git", branch: "main"),
                .package(url: "https://github.com/rule-codes/prisms", branch: "main"),
                .package(url: "https://github.com/apple/swift-nio.git", from: "2.0.0"),
                // see https://github.com/rule-codes/notes/issues/4 for why
                """
            #expect(Fleet.Composition.repositories(of: "rule-codes", namedIn: manifest) == ["optics", "prisms"])
        }

        @Test func `a plan splits by layer group and holds each tested repository's closure`() {
            typealias Node = Fleet.Composition.Plan.Node
            let nodes: [Node] = [
                .init(name: "c", kind: .standard, files: 100, dependencies: ["a", "outside"]),
                .init(name: "a", kind: .atom, files: 10, dependencies: []),
                .init(name: "b", kind: .atom, files: 10, dependencies: ["a"]),
                .init(name: "d", kind: nil, files: 5, dependencies: []),
            ]
            let plan = Fleet.Composition.Plan(nodes: nodes, budget: 40, prefix: "linux")
            #expect(
                plan.parts == [
                    .init(id: "linux-1", tested: ["a", "b"], members: ["a", "b"], files: 30),
                    .init(id: "linux-2", tested: ["c"], members: ["a", "c"], files: 120),
                    .init(id: "linux-3", tested: ["d"], members: ["d"], files: 10),
                ]
            )
            let only = Fleet.Composition.Plan(nodes: nodes, budget: 40, tested: ["c"], prefix: "macos")
            #expect(only.parts == [.init(id: "macos-1", tested: ["c"], members: ["a", "c"], files: 120)])
            #expect(
                only.json.serialize()
                    == #"{"parts":[{"id":"macos-1","tested":["c"],"members":["a","c"],"files":120}]}"#
            )
        }

        @Test func `a part whose first repository alone passes the budget tests no more than the bound`() {
            typealias Plan = Fleet.Composition.Plan
            let small = (0..<25).map { "small-\($0)" }
            let nodes: [Plan.Node] =
                small.map { .init(name: $0, kind: nil, files: 1, dependencies: []) }
                + [.init(name: "large", kind: nil, files: 100, dependencies: small)]
            let plan = Plan(nodes: nodes, budget: 40, prefix: "p")
            #expect(plan.parts.allSatisfy { $0.files <= 40 || $0.tested.count <= Plan.oversized })
            #expect(plan.parts.first?.files == 255)
            #expect(plan.parts.first?.tested.count == Plan.oversized)
            #expect(plan.parts.flatMap(\.tested).sorted() == nodes.map(\.name).sorted())
        }

        @Test func `two repositories that together pass the budget go in two parts`() {
            let nodes: [Fleet.Composition.Plan.Node] = [
                .init(name: "e", kind: .atom, files: 20, dependencies: []),
                .init(name: "f", kind: .atom, files: 20, dependencies: []),
            ]
            let plan = Fleet.Composition.Plan(nodes: nodes, budget: 40, prefix: "p")
            #expect(plan.parts.map(\.tested) == [["e"], ["f"]])
            #expect(Fleet.Composition.Plan(nodes: nodes, budget: 50, prefix: "p").parts.map(\.tested) == [["e", "f"]])
        }

        @Test func `a fork stands in no part with a package that takes its original`() {
            let nodes: [Fleet.Composition.Plan.Node] = [
                .init(name: "apple-swift-nio-http2", kind: nil, files: 1, dependencies: [], outside: ["apple/swift-nio"]),
                .init(name: "client", kind: nil, files: 1, dependencies: [], outside: ["apple/swift-log", "apple/swift-nio-http2"]),
                .init(name: "server", kind: nil, files: 1, dependencies: [], outside: ["apple/swift-log", "swiftlang/swift-syntax"]),
                .init(name: "swift-log", kind: nil, files: 1, dependencies: ["syntax"]),
                .init(name: "syntax", kind: nil, files: 1, dependencies: [], outside: ["swiftlang/swift-syntax"]),
            ]
            let plan = Fleet.Composition.Plan(nodes: nodes, budget: 1000, prefix: "p")
            #expect(plan.parts.map(\.tested) == [["swift-log", "syntax"], ["apple-swift-nio-http2", "server"], ["client"]])
        }

        @Test func `a part is halved with what is near together, and one repository is not halved`() {
            typealias Plan = Fleet.Composition.Plan
            let nodes: [Plan.Node] = [
                .init(name: "a", kind: nil, files: 1, dependencies: ["base"]),
                .init(name: "b", kind: nil, files: 1, dependencies: ["heavy"]),
                .init(name: "base", kind: nil, files: 5, dependencies: []),
                .init(name: "c", kind: nil, files: 1, dependencies: ["base"]),
                .init(name: "d", kind: nil, files: 1, dependencies: ["heavy"]),
                .init(name: "heavy", kind: nil, files: 100, dependencies: []),
            ]
            let division = Plan.Division(nodes: Swift.Dictionary(uniqueKeysWithValues: nodes.map { ($0.name, $0) }))
            let whole = division.part("p-1", testing: ["a", "b", "c", "d"])
            #expect(division.halves(of: whole, without: []).map(\.tested) == [["b", "d"], ["a", "c"]])
            #expect(division.halves(of: whole, without: []).map(\.members) == [["b", "d", "heavy"], ["a", "base", "c"]])
            #expect(division.halves(of: whole, without: ["a", "b", "c"]).isEmpty)
            #expect(!division.lightens(whole, without: ["a", "b", "c"]))
        }

        @Test
        func `halves that share nearly all their files lighten no build`() {
            func division(shared: Swift.Int) -> Fleet.Composition.Plan.Division {
                .init(nodes: [
                    "base": .init(name: "base", kind: nil, files: shared, dependencies: []),
                    "a": .init(name: "a", kind: nil, files: 100, dependencies: ["base"]),
                    "b": .init(name: "b", kind: nil, files: 100, dependencies: ["base"]),
                ])
            }
            let few = division(shared: 100)
            #expect(few.lightens(few.part("linux-1", testing: ["a", "b"]), without: []))
            let many = division(shared: 10000)
            #expect(!many.lightens(many.part("linux-1", testing: ["a", "b"]), without: []))
        }

        @Test func `a member's dynamic libraries are linked by a program of the root package, not by the tests`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            #expect(optics.libraries == ["Lens Interposition"])
            let manifest = try Fleet.Composition([optics, `Fleet.Composition Tests`.prisms()]).manifest(name: "fleet")
            let program = """
                        .executableTarget(
                            name: "Composed Libraries",
                            dependencies: [
                                .product(name: "Lens Interposition", package: "optics"),
                            ],
                            path: "Sources/Composed Libraries"
                        ),

                """
            #expect(manifest.contains(program))
            #expect(manifest.split(separator: "\n").filter { $0.contains("\"Lens Interposition\"") }.count == 1)
            var launched = optics
            launched.launched = false
            #expect(launched.libraries.isEmpty)
            #expect(!(try Fleet.Composition([`Fleet.Composition Tests`.prisms()]).manifest(name: "fleet").contains("Composed Libraries")))
        }
    }

    extension `Fleet.Composition Tests`.Test.`Edge Case` {
        @Test func `two members may have a test target of one name`() throws {
            let composition = try Fleet.Composition([
                `Fleet.Composition Tests`.prisms(), `Fleet.Composition Tests`.optics(),
            ])
            #expect(composition.members.map(\.name) == ["optics", "prisms"])
            #expect(composition.renamed(in: composition.members[0]) == ["Shared Tests"])
            #expect(composition.renamed(in: composition.members[1]) == ["Shared Tests"])
        }

        @Test func `a test target keeps its name when no other member has it`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let composition = try Fleet.Composition([optics])
            #expect(composition.renamed(in: optics).isEmpty)
            #expect(composition.addition(to: optics).contains("let renamed: Swift.Set<Swift.String> = []"))
        }

        @Test func `with some members' tests asked for, only theirs are kept, and --without-tests still leaves one out`() {
            let tested = Fleet.Composition.Member.tested
            #expect(tested("optics", [], []))
            #expect(!tested("optics", ["optics"], []))
            #expect(tested("optics", [], ["optics"]))
            #expect(!tested("prisms", [], ["optics"]))
            #expect(!tested("optics", ["optics"], ["optics"]))
        }

        @Test func `of two members with a library target of one name the later leaves, with its dependents`() throws {
            var prisms = `Fleet.Composition Tests`.prisms()
            prisms.manifest = .init(name: "prisms", toolsVersion: prisms.manifest.toolsVersion, targets: [.init(name: "Lens", kind: .regular)])
            var spectra = `Fleet.Composition Tests`.prisms(depending: ["prisms"])
            spectra.name = "spectra"
            spectra.manifest = .init(
                name: "spectra",
                toolsVersion: spectra.manifest.toolsVersion,
                dependencies: spectra.manifest.dependencies,
                targets: [.init(name: "Spectrum", kind: .regular)]
            )
            let composition = try Fleet.Composition([spectra, prisms, `Fleet.Composition Tests`.optics()])
            #expect(composition.members.map(\.name) == ["optics"])
            #expect(
                composition.departures == [
                    .init(member: "prisms", state: .excepted, detail: "optics also declares its target \"Lens\"; prisms is left out"),
                    .init(
                        member: "spectra",
                        state: .notbuilt,
                        detail: "it depends on prisms, which is left out: optics also declares its target \"Lens\""
                    ),
                ]
            )
        }

        @Test func `the folded member is the one with a suffix, or the one that begins the target's name`() {
            #expect(Fleet.Composition.folded("bit", "bit-pattern", target: "Bit") == "bit-pattern")
            #expect(Fleet.Composition.folded("lens", "predecessor", target: "Predecessor Test Support") == "predecessor")
            #expect(Fleet.Composition.folded("index", "ordinal", target: "Index Ordinal") == "index")
            #expect(Fleet.Composition.folded("alpha", "beta", target: "Shared") == "beta")
        }

        @Test func `a namespace stays and the document that declares its target is folded, under the old name and the new`() {
            #expect(Fleet.Composition.folded("iso", "iso-8601", target: "ISO") == "iso-8601")
            #expect(Fleet.Composition.folded("iso-8601", "iso-publications", target: "ISO") == "iso-8601")
            #expect(Fleet.Composition.folded("iso", "iso-publications", target: "ISO") == "iso")
        }

        @Test func `two checkouts of one name are refused`() {
            var second = `Fleet.Composition Tests`.optics()
            second.checkout = File.Directory("/elsewhere/optics")
            #expect {
                _ = try Fleet.Composition([`Fleet.Composition Tests`.optics(), second])
            } throws: { error in
                "\(error)" == "two checkouts are named optics: /checkouts/optics and /elsewhere/optics"
            }
        }

        @Test func `a manifest older than traits passes no traits on`() throws {
            let prisms = `Fleet.Composition Tests`.prisms(tools: .init(major: 6, minor: 0))
            let composition = try Fleet.Composition([prisms])
            #expect(!composition.addition(to: prisms).contains("traits: "))
            #expect(composition.manifest(name: "fleet").hasPrefix("// swift-tools-version: 6.0\n"))
        }

        @Test func `a member older than what the addition uses gives a root manifest and a copy at 5.9`() throws {
            let prisms = `Fleet.Composition Tests`.prisms(tools: .init(major: 5, minor: 3))
            let manifest = try Fleet.Composition([prisms]).manifest(name: "fleet")
            #expect(manifest.hasPrefix("// swift-tools-version: 5.9\n"))
            let body = "\nimport PackageDescription\n"
            for line in ["// swift-tools-version:5.3", "// swift-tools-version: 5.3", "//swift-tools-version:5.3.0"] {
                #expect(Fleet.Composition.raised(line + body, of: prisms) == "// swift-tools-version: 5.9" + body)
            }
        }

        @Test func `a manifest SwiftPM did not read, or one new enough, keeps its version`() {
            let old = `Fleet.Composition Tests`.prisms(tools: .init(major: 5, minor: 3))
            let new = `Fleet.Composition Tests`.prisms(tools: .init(major: 5, minor: 10))
            #expect(Fleet.Composition.raised("// swift-tools-version:5.1\n", of: old) == "// swift-tools-version:5.1\n")
            #expect(Fleet.Composition.raised("// swift-tools-version:5.10\n", of: new) == "// swift-tools-version:5.10\n")
            let oldest = `Fleet.Composition Tests`.prisms(tools: Fleet.Composition.oldest)
            #expect(Fleet.Composition.raised("//swift-tools-version:5.9\n", of: oldest) == "//swift-tools-version:5.9\n")
        }

        @Test func `a version line is raised in each form SwiftPM reads, and what follows it stays`() {
            let old = `Fleet.Composition Tests`.prisms(tools: .init(major: 5, minor: 1))
            for (line, raised) in [
                ("//swift-tools-version : 5.1.3\nimport", "// swift-tools-version: 5.9\nimport"),
                ("//  swift-tools-version:5.1;(experimental)\n", "// swift-tools-version: 5.9;(experimental)\n"),
                ("// swift-tools-version:5.1.\n", "// swift-tools-version: 5.9.\n"),
            ] {
                #expect(Fleet.Composition.raised(line, of: old) == raised)
            }
            for kept in [
                "swift-tools-version:5.1", "// swift-tools:5.1", "// swift-tools-version 5.1", "// swift-tools-version:5", "// swift-tools-version:5.", "// swift-tools-version:.1",
                "// swift-tools-version:5.2",
            ] {
                #expect(Fleet.Composition.raised(kept, of: old) == kept)
            }
        }

        @Test func `with deprecations as warnings, each target of a member gets the setting last`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            let stated = try Fleet.Composition([optics])
            let lenient = try Fleet.Composition([optics], deprecations: .warnings)
            #expect(!stated.addition(to: optics).contains("DeprecatedDeclaration"))
            #expect(lenient.addition(to: optics).contains(".treatWarning(\"DeprecatedDeclaration\", as: .warning)"))
        }

        @Test func `with default traits only, no trait is named`() throws {
            let manifest = try Fleet.Composition([`Fleet.Composition Tests`.optics()], traits: .defaults)
                .manifest(name: "fleet")
            #expect(manifest.contains(".package(path: \"packages/optics\"),"))
        }

        @Test func `a member that is not tested keeps its sources and has no tests`() throws {
            var optics = `Fleet.Composition Tests`.optics()
            optics.tested = false
            #expect(optics.tests.isEmpty)
            #expect(optics.twins.isEmpty)
            #expect(optics.omitted.map(\.name) == ["Lens Tests", "Shared Tests", "Tool Tests"])
            let manifest = try Fleet.Composition([optics]).manifest(name: "fleet")
            #expect(!manifest.contains(".testTarget("))
            #expect(manifest.contains(".product(name: \"optics (sources)\", package: \"optics\")"))
        }

        @Test func `a member whose executables are left out has none in the root package or in the addition`() throws {
            var optics = `Fleet.Composition Tests`.optics()
            optics.launched = false
            #expect(optics.executables.isEmpty)
            #expect(optics.tests.map(\.name) == ["Lens Tests", "Shared Tests", "Tool Tests"])
            let composition = try Fleet.Composition([optics])
            #expect(!composition.manifest(name: "fleet").contains(".product(name: \"lens-tool\""))
            #expect(composition.addition(to: optics).contains("let executables: [Swift.String] = []"))
        }

        @Test func `a member without traits is named with no trait`() throws {
            var optics = `Fleet.Composition Tests`.optics()
            optics.traited = false
            #expect(try Fleet.Composition([optics]).manifest(name: "fleet").contains(".package(path: \"packages/optics\"),"))
        }

        @Test func `a member with no tests has no test target in the root package`() throws {
            let manifest = try Fleet.Composition([`Fleet.Composition Tests`.prisms(tests: false)]).manifest(name: "fleet")
            #expect(!manifest.contains(".testTarget("))
            #expect(manifest.contains(".product(name: \"prisms (sources)\", package: \"prisms\")"))
        }
    }

    extension `Fleet.Composition Tests`.Test.Integration {
        static func root() throws -> File.Directory {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-composition-test", key: "", suffix: "")
            let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-composition-test-"))
            try File.Directory(File.Path("\(root.path)/prisms/Sources")).create.recursive()
            try File(File.Path("\(root.path)/prisms/Package.swift")).write.atomic("// swift-tools-version: 6.4\n")
            return root
        }

        @Test(.hang) func `a member's package links to the checkout and ends its manifest with the addition`() throws {
            let root = try Self.root()
            defer { try? root.delete.recursive() }
            var prisms = `Fleet.Composition Tests`.prisms()
            prisms.checkout = File.Directory(File.Path("\(root.path)/prisms"))
            let composition = try Fleet.Composition([prisms])
            let written = File.Directory(File.Path("\(root.path)/fleet"))
            try composition.write(into: written)
            try composition.write(into: written)

            let link = File.Path("\(written.path)/packages/prisms/Sources")
            #expect("\(try File.System.Link.Read.Target.target(of: link))" == "\(root.path)/prisms/Sources")
            let manifest = try Fleet.Composition.text(at: File.Path("\(written.path)/packages/prisms/Package.swift"))
            #expect(manifest == "// swift-tools-version: 6.4\n" + composition.addition(to: prisms))
            let rootManifest = try Fleet.Composition.text(at: File.Path("\(written.path)/Package.swift"))
            #expect(rootManifest == (composition.manifest(name: "fleet")))
            #expect(File(File.Path("\(written.path)/Tests/prisms/prisms.swift")).stat.isFile)
        }

        @Test func `a package this command did not write is not written over`() throws {
            let root = try Self.root()
            defer { try? root.delete.recursive() }
            var prisms = `Fleet.Composition Tests`.prisms()
            prisms.checkout = File.Directory(File.Path("\(root.path)/prisms"))
            let composition = try Fleet.Composition([prisms])
            let other = File.Directory(File.Path("\(root.path)/other"))
            try File.Directory(File.Path("\(other.path)/Sources")).create.recursive()
            try File(File.Path("\(other.path)/Package.swift")).write.atomic("// swift-tools-version: 6.4\n")
            #expect {
                try composition.write(into: other)
            } throws: { error in
                "\(error)" == "\(other.path)/Package.swift was not written by this command; it is not written over"
            }
            #expect(File(File.Path("\(other.path)/Sources")).stat.isDirectory)
        }
    }

    extension `Fleet.Composition Tests`.Test.Unit {
        @Test func `a target that states no type and holds a main file is composed as a program`() throws {
            let root = try `Fleet.Composition Tests`.Test.Integration.root()
            defer { try? root.delete.recursive() }
            try File.Directory(File.Path("\(root.path)/Sources/Tool")).create.recursive()
            try File(File.Path("\(root.path)/Sources/Tool/main.swift")).write.atomic("")
            let rainbow = Fleet.Composition.Member(
                name: "rainbow",
                checkout: root,
                entries: ["Package.swift", "Sources"],
                manifest: .init(
                    name: "rainbow",
                    toolsVersion: .init(major: 6, minor: 4, patch: 0),
                    targets: [.init(name: "Lens", kind: .regular), .init(name: "Tool", kind: .regular)]
                )
            )
            #expect(rainbow.implicit == ["Tool"])
            #expect(rainbow.executables == ["Tool"])
            let addition = try Fleet.Composition([rainbow]).addition(to: rainbow)
            #expect(addition.contains(#"+ ["Tool"] as [Swift.String])"#))
            #expect(addition.contains("!programs.contains($0.name) }"))
        }

        @Test func `the layers start with the members that depend on no member, and a member follows all it depends on`() {
            let optics = `Fleet.Composition Tests`.optics()
            let prisms = `Fleet.Composition Tests`.prisms(depending: ["optics", "swift-syntax"])
            var lenses = `Fleet.Composition Tests`.prisms(depending: ["prisms", "optics"])
            lenses.name = "lenses"
            var glass = `Fleet.Composition Tests`.prisms()
            glass.name = "glass"
            #expect(Fleet.Composition.layers(of: [lenses, prisms, glass, optics]) == [["glass", "optics"], ["prisms"], ["lenses"]])
        }
    }
#endif
