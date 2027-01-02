#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Either
    import Environment
    import File_System
    import JSON
    import Package_Manager_Model
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing
    import Thread

    @testable import Fleet_Command

    extension Fleet.Application.Compose {
        @Suite(.instance, .hang) struct `Run Test` {
            typealias Compose = Fleet.Application.Compose
            typealias Stage = Fleet.Application.Stage

            struct Repositories {
                let stage: Stage

                static func made() throws -> Self { .init(stage: try Stage()) }

                func package(
                    _ name: Swift.String,
                    taking addresses: [Swift.String] = [],
                    targets: [Swift.String]? = nil,
                    more: Swift.String = "",
                    products: [Swift.String] = [],
                    in folder: Swift.String = ""
                ) throws {
                    let target = name.prefix(1).uppercased() + name.dropFirst()
                    let targets = targets ?? [#".target(name: "\#(target)")"#, #".testTarget(name: "\#(target) Tests", dependencies: ["\#(target)"])"#]
                    let manifest = """
                        // swift-tools-version: 6.4
                        import PackageDescription
                        let package = Package(
                            name: "\(name)",
                            products: [\(products.joined(separator: ", "))],
                            \(more)
                            dependencies: [\(addresses.map { #".package(url: "\#($0)", branch: "main")"# }.joined(separator: ", "))],
                            targets: [\(targets.joined(separator: ", "))]
                        )

                        """
                    try stage.write(manifest, to: "\(folder)\(name)/Package.swift")
                    try stage.write("public enum \(target) {}\n", to: "\(folder)\(name)/Sources/\(target)/\(target).swift")
                    try stage.write("import \(target)\n", to: "\(folder)\(name)/Tests/\(target) Tests/\(target) Tests.swift")
                }

                static func address(_ name: Swift.String) -> Swift.String { "https://github.com/rule-codes/\(name)" }

                func swift(resolve: Swift.String = ":", _ build: Swift.String) async throws {
                    let real = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "command -v swift"]).out.filter { !$0.isNewline }
                    let body = """
                        case "$*" in *dump-package* | *-version*) exec '\(real)' "$@";; esac
                        fails() { [ -d "packages/$1" ] && { echo "$PWD/packages/$1/$2:1:1: error: $3"; exit 1; }; }
                        runner() {
                          mkdir -p .build/out/Products/Debug-linux
                          { echo '#!/bin/sh'; cat; } > ".build/out/Products/Debug-linux/$1-composed-test-runner"
                          chmod +x ".build/out/Products/Debug-linux/$1-composed-test-runner"
                        }
                        if [ "$1 $2" = "package resolve" ]; then
                          \(resolve)
                          exit 0
                        fi
                        \(build)
                        exit 0
                        """
                    try stage.tool("swift", body)
                }

                var results: [Swift.String] {
                    get throws {
                        try stage.text("composition/results.jsonl").split(separator: "\n").map { line in
                            let row = try JSON.parse(Swift.String(line))
                            let tests = Swift.Int(row["tests"]).map { " (\($0))" } ?? ""
                            return "\(Swift.String(row["name"])) \(Swift.String(row["state"]))\(tests): \(Swift.String(row["detail"]))"
                        }
                    }
                }

                var builds: [Swift.String] { get throws { try stage.calls.filter { $0.hasPrefix("swift build") } } }
            }

            @Test(arguments: [
                (["--configuration", "fast"], "--configuration is debug or release, not fast"),
                (["--test-timeout", "0"], "--test-timeout is 1 second or more, not 0"),
                (["--jobs", "0"], "--jobs is 1 or more, not 0"),
                (["--test", "--build"], "--test and --build: --test builds already"),
                (["--xcodebuild"], "--xcodebuild goes with --build"),
                (["--weigh"], "--weigh goes with --build, without --xcodebuild"),
                (["--weigh", "--build", "--xcodebuild"], "--weigh goes with --build, without --xcodebuild"),
                (["--trace"], "--trace goes with --build, without --xcodebuild"),
                (["--trace", "--build", "--xcodebuild"], "--trace goes with --build, without --xcodebuild"),
                (["--with-tests", "gone"], "--with-tests names gone, which the list of repositories does not"),
            ])
            func `an option that does not fit is refused with exit status 2`(options: [Swift.String], said: Swift.String) async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try await fleet.swift("exit 9")
                let ended = try await fleet.stage.run(["compose", "alpha"] + options, exit: 2)
                #expect(ended.err == "rule codes compose: \(said)\n")
            }

            #if !os(macOS)
                @Test
                func `--xcodebuild is refused off macOS`() async throws {
                    let fleet = try Repositories.made()
                    let ended = try await fleet.stage.run("compose", "alpha", "--build", "--xcodebuild", exit: 2)
                    #expect(ended.err == "rule codes compose: --xcodebuild needs macOS\n")
                }
            #endif

            @Test
            func `without --test or --build the package is written, and what it leaves out is named`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha", products: [#".executable(name: "tool", targets: ["Tool"])"#], in: "")
                try fleet.package(
                    "alpha",
                    targets: [#".target(name: "Alpha")"#, #".executableTarget(name: "Tool")"#, #".testTarget(name: "Alpha Tests")"#],
                    products: [#".executable(name: "tool", targets: ["Tool"])"#]
                )
                try fleet.package("beta")
                try fleet.package("beta-more", targets: [#".target(name: "Beta")"#])
                try await fleet.swift("exit 9")
                let ended = try await fleet.stage.run("compose", "alpha", "beta", "beta-more", "--without-tests", "beta")
                let into = "\(fleet.stage.root)/composition"
                #expect(
                    ended.out.split(separator: "\n").map(Swift.String.init) == [
                        #"left out: beta-more: beta also declares its target "Beta"; beta-more is left out"#,
                        #"left out: the test target "Beta Tests" of beta: --without-tests names the repository"#,
                        "\(into): 2 packages, 1 with tests, 1 executables",
                        "  cd \(into) && swift build && swift test",
                    ]
                )
                #expect(ended.err.isEmpty)
                #expect(try fleet.stage.exists("composition/packages/alpha/Package.swift"))
                #expect(try !fleet.stage.exists("composition/packages/beta-more"))
                let without = try await fleet.stage.run("compose", "alpha", "beta", "--without-executables", "alpha")
                #expect(without.out.contains("\(into): 2 packages, 2 with tests, 0 executables\n"))
            }

            @Test
            func `a loop is named on standard error, and --loops writes nothing and exits 1 for one`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha", taking: [Repositories.address("beta")])
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try fleet.package("gamma")
                try await fleet.swift("exit 9")
                let written = try await fleet.stage.run("compose", "alpha", "beta")
                #expect(written.err.hasPrefix("loop of 2 packages: alpha → beta"))
                #expect(written.err.hasSuffix(": it has no bottom-up order\n"))
                let listed = try await fleet.stage.run("compose", "alpha", "beta", "gamma", "--loops", "--into", "other", exit: 1)
                #expect(listed.out.hasPrefix("loop of 2 packages: alpha → beta"))
                #expect(listed.out.hasSuffix("\n3 packages, 1 loops\n"))
                #expect(try !fleet.stage.exists("other/Package.swift"))
                #expect(try await fleet.stage.run("compose", "gamma", "--loops").out == "1 packages, 0 loops\n")
            }

            @Test
            func `--parts prints the parts, with the files of each repository's sources and tests counted`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try fleet.stage.write(#"{"placement":[{"repository":"rule-codes/alpha","class":"atom"}]}"#, to: "inventory.json")
                try await fleet.swift("exit 9")
                let options = ["compose", "alpha", "beta", "--inventory", "inventory.json", "--parts", "3"]
                let ended = try await fleet.stage.run(options + ["--platform", "wasm", "--with-tests", "beta"])
                let parts = try JSON.parse(ended.out)["parts"].array ?? []
                #expect(parts.count == 1)
                #expect(parts.first.map { Swift.String($0["id"]).hasPrefix("wasm-") } == true)
                #expect(parts.first.map { ($0["tested"].array ?? []).map { Swift.String($0) } } == ["beta"])
                #expect(parts.first.map { ($0["members"].array ?? []).map { Swift.String($0) } } == ["alpha", "beta"])
                #expect(parts.first.flatMap { Swift.Int($0["files"]) } == 4 + 2 * 5)
                let whole = try await fleet.stage.run(options)
                #expect((try JSON.parse(whole.out)["parts"].array ?? []).allSatisfy { Swift.String($0["id"]).hasPrefix("\(Compose.platformName)-") })
                #expect(try !fleet.stage.exists("composition/Package.swift"))
            }

            @Test
            func `a repository whose sources fail leaves with those that need it, and the rest is built again`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try fleet.package("gamma")
                try fleet.package("delta")
                try await fleet.swift(
                    """
                    grep -q '"Delta Tests"' packages/delta/Package.swift && [ ! -e again ] && { : > again; fails delta "Tests/Delta Tests/A.swift" "torn"; }
                    fails alpha Sources/Alpha/Alpha.swift broken
                    """
                )
                try fleet.stage.write("old", to: "composition/logs/old.log")
                let ended = try await fleet.stage.run(
                    "compose",
                    "alpha",
                    "beta",
                    "gamma",
                    "delta",
                    "--build",
                    "--jobs",
                    "2",
                    "--configuration",
                    "release",
                    "--platform",
                    "wasm",
                    exit: 1
                )
                #expect(
                    try fleet.results == [
                        "alpha red: its sources do not compile: alpha/Sources/Alpha/Alpha.swift:1:1: error: broken",
                        "beta notbuilt: it depends on alpha, whose sources do not compile",
                        "delta red: its tests do not compile: delta/Tests/Delta Tests/A.swift:1:1: error: torn",
                        "gamma green: it builds; its tests were not run",
                    ]
                )
                #expect(ended.out.contains("round 1: 4 packages, the build ended with "))
                #expect(ended.out.contains("round 3: 2 packages, the build ended with "))
                #expect(ended.out.contains("built in 3 runs of the build tool\n"))
                #expect(ended.out.contains("alpha: red: its sources"))
                #expect(!ended.out.contains("gamma: green"))
                #expect(ended.out.hasSuffix("\n1 of 4 repositories build; 3 do not\n"))
                #expect(try fleet.builds.allSatisfy { $0 == "swift build --build-tests -c release -Xswiftc -enable-testing --jobs 2" })
                #expect(try !fleet.stage.exists("composition/logs/old.log"))
                #expect(try fleet.stage.text("composition/tests.jsonl") == #"{"name":"delta","modules":[]}"# + "\n" + #"{"name":"gamma","modules":["Gamma_Tests"]}"# + "\n")
                #expect(try fleet.stage.text("composition/crashes.jsonl").isEmpty)
                let first = try fleet.stage.text("composition/results.jsonl").split(separator: "\n").first
                #expect(try JSON.parse(Swift.String(first ?? ""))["platform"] == "wasm")
            }

            @Test
            func `a repository left out for a target of another stays out when that other leaves too`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("alpha-more", targets: [#".target(name: "Alpha")"#])
                try fleet.package("gamma")
                try await fleet.swift("fails alpha Sources/Alpha/Alpha.swift broken")
                let ended = try await fleet.stage.run("compose", "alpha", "alpha-more", "gamma", "--build", exit: 1)
                #expect(ended.out.contains("round 1: 2 packages, the build ended with "))
                #expect(ended.out.contains("round 2: 1 packages, the build ended with "))
            }

            @Test
            func `a compiler that crashes is run once more, and the crash is kept`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta")
                try await fleet.swift(
                    """
                    [ -e again ] || {
                      : > again
                      for name in beta/Sources/Beta/Beta alpha/Sources/Alpha/Alpha; do echo "Stack dump:"; echo "1. swift-frontend -frontend -c -primary-file $PWD/packages/$name.swift"; done
                      exit 1
                    }
                    """
                )
                let ended = try await fleet.stage.run("compose", "alpha", "beta", "--build")
                #expect(ended.out.contains("the compiler crashed; the build runs once more\n"))
                #expect(ended.out.hasSuffix("\n2 of 2 repositories build; 0 do not\n"))
                let crashes = try fleet.stage.text("composition/crashes.jsonl").split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                #expect(crashes.map { Swift.String($0["name"]) } == ["alpha", "beta"])
                #expect(crashes.first.map { Swift.String($0["detail"]).hasPrefix("the compiler crashed on alpha/Sources/Alpha/Alpha.swift: ") } == true)
            }

            @Test
            func `a build tool that crashes is run again, and the run that ends gives the verdict`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try await fleet.swift("[ -e again ] || { : > again; kill -SEGV $$; }")
                let ended = try await fleet.stage.run("compose", "alpha", "--build")
                #expect(ended.out.contains("the build tool crashed with \(Process.Status.signaled(signal: 11))"))
                #expect(try fleet.results == ["alpha green: it builds; its tests were not run"])
            }

            @Test(arguments: [
                (
                    "echo 'last words'; kill -SEGV $$",
                    "the build failed without an error in a repository's files: \(Process.Status.signaled(signal: 11)); its output ends:\nlast words"
                ),
                ("kill -9 $$", "the build was killed (round 1); it may have run out of memory"),
                ("echo 'error: no space left'; exit 1", "the build failed without an error in a repository's files: error: no space left"),
                ("exit 3", "the build failed without an error in a repository's files: \(Process.Status.exited(code: 3)); it wrote nothing"),
                (
                    "echo 'first line'; echo 'last words'; exit 3",
                    "the build failed without an error in a repository's files: \(Process.Status.exited(code: 3)); its output ends:\nfirst line\nlast words"
                ),
            ])
            func `a build that fails in no repository gives none a verdict`(build: Swift.String, detail: Swift.String) async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta")
                try await fleet.swift(build)
                _ = try await fleet.stage.run("compose", "alpha", "beta", "--build", exit: 1)
                #expect(try fleet.results == ["alpha notrun: \(detail)", "beta notrun: \(detail)"])
            }

            @Test(arguments: ["resolve", "build"])
            func `a refused manifest leaves its repository out, whether resolve or the build says so`(step: Swift.String) async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try fleet.package("gamma")
                let refusal = "[ -d packages/alpha ] && { echo \"error: 'alpha': its product is empty\"; exit 1; }"
                try await fleet.swift(resolve: step == "resolve" ? refusal : ":", step == "build" ? "\(refusal); exit 0" : "exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "gamma", "--build", exit: 1)
                #expect(
                    try fleet.results == [
                        "alpha notrun: its manifest is refused: its product is empty",
                        "beta notbuilt: it depends on alpha, whose manifest is refused",
                        "gamma green: it builds; its tests were not run",
                    ]
                )
            }

            @Test
            func `a repository that asks for a trait another does not declare is red, and the others are built`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try fleet.package("gamma")
                let error = "Trait 'XML' enabled by package 'alpha' (alpha) is not declared by package 'gamma' (gamma)."
                let other = "Trait 'XML' enabled by package 'zeta' (zeta) is not declared by package 'gamma' (gamma)."
                try await fleet.swift(resolve: "[ -d packages/alpha ] && { echo \"error: \(other)\"; echo \"error: \(error)\"; exit 1; }", "exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "gamma", "--build", exit: 1)
                #expect(
                    try fleet.results == [
                        "alpha red: it asks for a trait that is not there: \(error)",
                        "beta notbuilt: it depends on alpha, which asks for a trait that is not there",
                        "gamma green: it builds; its tests were not run",
                    ]
                )
            }

            @Test
            func `a composition too large for one build is built stage by stage before its tests`() async throws {
                let fleet = try Repositories.made()
                for name in ["alpha", "beta"] {
                    try fleet.package(name)
                    let target = name.prefix(1).uppercased() + name.dropFirst()
                    for number in 0..<3100 { try fleet.stage.write("", to: "\(name)/Sources/\(target)/F\(number).swift") }
                }
                try await fleet.swift("exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "--build", exit: 0)
                let built = try fleet.builds
                #expect(built.count == 3, "\(built)")
                #expect(built.first?.contains("--target Composed Stage 1") == true, "\(built)")
                #expect(built.dropFirst().first?.contains("--target Composed Stage 2") == true, "\(built)")
                #expect(built.last?.contains("--build-tests") == true, "\(built)")
            }

            @Test
            func `the suite of a member that links too much is built by itself before the tests`() async throws {
                let fleet = try Repositories.made()
                for name in ["alpha", "beta"] { try fleet.package(name) }
                for number in 0..<18001 { try fleet.stage.write("", to: "alpha/Sources/Alpha/F\(number).swift") }
                try await fleet.swift("exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "--build", exit: 0)
                let built = try fleet.builds
                #expect(built.contains { $0.contains("--target alpha-composed") }, "\(built)")
            }

            @Test
            func `a repository is asked for its own error at the versions the composition takes, not at those it pins`() async throws {
                let fleet = try Repositories.made()
                let product = #".target(name: "Alpha", dependencies: [.product(name: "Bench", package: "bench")])"#
                try fleet.package("alpha", taking: ["https://github.com/other/bench"], targets: [product])
                let pins = "\(fleet.stage.root)/alpha/Package.resolved"
                try Fleet.Application.Compose.write("{}\n", at: pins)
                let error = "error: The package product 'Bench-product' requires minimum platform version 15.0 for the macOS platform, but this target supports 12.0"
                try await fleet.swift("[ -f Package.resolved ] || { echo \"\(error)\"; exit 1; }; exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "--build", exit: 1)
                #expect(try fleet.results == ["alpha red: its own manifest does not build: \(error)"])
                #expect(Fleet.CI.Command.text(atPath: pins) == "{}\n")
            }

            @Test(arguments: [false, true])
            func `a repository that is asked for its own error gets every trait, unless the default traits are asked for`(isDefault: Swift.Bool) async throws {
                let fleet = try Repositories.made()
                let product = #".target(name: "Alpha", dependencies: [.product(name: "Bench", package: "bench")])"#
                try fleet.package("alpha", taking: ["https://github.com/other/bench"], targets: [product], more: #"traits: ["Extra"],"#)
                let error = "error: The package product 'Bench-product' requires minimum platform version 15.0 for the macOS platform, but this target supports 12.0"
                try await fleet.swift("echo \"\(error)\"; exit 1")
                _ = try await fleet.stage.run(["compose", "alpha", "--build"] + (isDefault ? ["--default-traits"] : []), exit: 1)
                #expect(try fleet.results == ["alpha red: its own manifest does not build: \(error)"])
                let builds = try fleet.builds
                #expect(builds.contains { $0.contains("--enable-all-traits") } == !isDefault, "\(builds)")
            }

            @Test(arguments: ["resolve", "build"])
            func `a repository whose own manifest gives the error is red with that line, and one whose composition gives it is not`(step: Swift.String) async throws {
                let fleet = try Repositories.made()
                let product = #".target(name: "NAME", dependencies: [.product(name: "Bench", package: "bench")])"#
                for name in ["alpha", "beta"] {
                    try fleet.package(name, taking: ["https://github.com/other/bench"], targets: [product.replacing("NAME", with: name.prefix(1).uppercased() + name.dropFirst())])
                }
                try fleet.package("gamma")
                let error = "error: The package product 'Bench-product' requires minimum platform version 15.0 for the macOS platform, but this target supports 12.0"
                let raised = #"case "$PWD" in */alpha) no=1;; *) [ -d packages/alpha ] && no=1;; esac; [ -n "$no" ] && { echo "\#(error)"; exit 1; }"#
                try await fleet.swift(resolve: step == "resolve" ? raised : ":", step == "build" ? "\(raised); exit 0" : "exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "gamma", "--build", exit: 1)
                #expect(
                    try fleet.results == [
                        "alpha red: its own manifest does not build: \(error)",
                        "beta green: it builds; its tests were not run",
                        "gamma green: it builds; its tests were not run",
                    ]
                )
                #expect(try fleet.stage.exists("composition/logs/own-beta.log"))
                #expect(try !fleet.stage.exists("composition/logs/own-gamma.log"))
            }

            @Test(arguments: ["resolve", "build"])
            func `a fork that cannot stand beside the others is left out of their graph`(step: Swift.String) async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("log")
                let head = try await fleet.stage.repository("log", origin: "https://github.com/rule-forks/log")
                let clash = "[ -d packages/log ] && { echo \"error: Dependencies could not be resolved because 'log' takes b\"; exit 1; }"
                try await fleet.swift(resolve: step == "resolve" ? clash : ":", step == "build" ? "\(clash); exit 0" : "exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "log", "--build", exit: 1)
                let reason = "error: Dependencies could not be resolved because 'log' takes b"
                #expect(
                    try fleet.results == [
                        "alpha green: it builds; its tests were not run",
                        "log notrun: it cannot stand in one graph with the packages beside it: \(reason)",
                    ]
                )
                let last = try fleet.stage.text("composition/results.jsonl").split(separator: "\n").last
                #expect(try Swift.String(JSON.parse(Swift.String(last ?? ""))["sha"]) == head)
            }

            @Test
            func `a package that does not resolve gives no repository a verdict, and says the first error`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try await fleet.swift(resolve: #"[ -e said ] && exit 4; : > said; echo "error: no network"; exit 1"#, "exit 9")
                _ = try await fleet.stage.run("compose", "alpha", "--build", exit: 1)
                #expect(try fleet.results == ["alpha notrun: the package did not resolve: error: no network"])
                _ = try await fleet.stage.run("compose", "alpha", "--build", exit: 1)
                #expect(try fleet.results == ["alpha notrun: the package did not resolve: \(Process.Status.exited(code: 4)); it wrote nothing"])
                #expect(try fleet.builds.isEmpty)
            }

            @Test
            func `a fork leaves the graph where a fetched package takes its original`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("swift-log", targets: [#".target(name: "Log", path: "Sources")"#])
                _ = try await fleet.stage.repository("swift-log", origin: "https://github.com/rule-forks/swift-log")
                let fetched =
                    "mkdir -p .build/checkouts/other .build/checkouts/bare; "
                    + #"echo '.package(url: "https://github.com/apple/swift-log", from: "1.0.0")' > .build/checkouts/other/Package.swift"#
                try await fleet.swift(resolve: fetched, "exit 0")
                _ = try await fleet.stage.run("compose", "alpha", "swift-log", "--build", exit: 1)
                #expect(
                    try fleet.results == [
                        "alpha green: it builds; its tests were not run",
                        "swift-log notrun: it cannot stand in one graph with the packages beside it: another package takes its original",
                    ]
                )
            }

            @Test
            func `a fetched package that names a repository of the list by address stops the run`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                let fetched =
                    "mkdir -p .build/checkouts/other .build/checkouts/bare; "
                    + #"echo '.package(url: "https://github.com/rule-codes/alpha", branch: "main")' > .build/checkouts/other/Package.swift"#
                try await fleet.swift(resolve: fetched, "exit 0")
                let ended = try await fleet.stage.run("compose", "alpha", "--build", exit: 2)
                #expect(ended.err.contains("so the graph would not load: other (names alpha). Add it to the list"))
            }

            @Test
            func `a build that never succeeds ends after --rounds, and says so of what is left`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta")
                try await fleet.swift("fails alpha Sources/Alpha/Alpha.swift broken")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "--build", "--rounds", "1", exit: 1)
                #expect(try fleet.results.last == "beta notrun: the build did not succeed in 1 rounds")
                _ = try await fleet.stage.run("compose", "alpha", "--build", "--rounds", "0", exit: 1)
                #expect(try fleet.results == ["alpha red: its sources do not compile: alpha/Sources/Alpha/Alpha.swift:1:1: error: broken"])
                #expect(try fleet.builds.count == 2)
            }

            @Test
            func `after three failed rounds each repository left is built alone, layer by layer`() async throws {
                let fleet = try Repositories.made()
                for name in ["one", "two", "three"] { try fleet.package(name) }
                try fleet.package("crash")
                try fleet.package("tests")
                try fleet.package("files")
                try fleet.package("lone", targets: [#".target(name: "Lone")"#])
                try fleet.package("user", taking: [Repositories.address("lone")])
                try fleet.package(
                    "tool",
                    targets: [#".executableTarget(name: "Tool")"#],
                    products: [#".executable(name: "tool", targets: ["Tool"])"#]
                )
                try fleet.package(
                    "last",
                    targets: [#".target(name: "Last")"#],
                    products: [#".library(name: "Last", type: .dynamic, targets: ["Last"])"#]
                )
                try await fleet.swift(
                    """
                    case "$*" in
                      *"--product crash (tests)"*) [ -e again ] || { : > again; echo "Stack dump:"; echo "1. swift-frontend -frontend -c $PWD/packages/crash/Sources/Crash/Crash.swift"; exit 1; };;
                      *"--product tests (tests)"*) exit 5;;
                      *"--product files (tests)"*) fails files "Tests/Files Tests/A.swift" torn;;
                      *"--product lone (sources)"*) echo "error: link failed"; exit 1;;
                      *"--product tool"*) fails tool Sources/Tool/Tool.swift broken;;
                      *"--product "*) exit 0;;
                      *) for name in one two three; do fails $name Sources/A.swift broken; done; [ -d packages/lone ] && exit 7;;
                    esac
                    exit 0
                    """
                )
                let names = ["crash", "files", "last", "lone", "one", "tests", "three", "tool", "two", "user"]
                let ended = try await fleet.stage.run(["compose"] + names + ["--build"], exit: 1)
                let states = try fleet.results.map { Swift.String($0) }
                let status = Process.Status.exited(code: 5)
                #expect(
                    states == [
                        "crash green: it builds; its tests were not run",
                        "files red: its tests do not compile: files/Tests/Files Tests/A.swift:1:1: error: torn",
                        "last green: it builds; its tests were not run",
                        "lone red: its product lone (sources) does not build: error: link failed",
                        "one red: its sources do not compile: one/Sources/A.swift:1:1: error: broken",
                        "tests red: its tests do not build: \(status)",
                        "three red: its sources do not compile: three/Sources/A.swift:1:1: error: broken",
                        "tool red: its sources do not compile: tool/Sources/Tool/Tool.swift:1:1: error: broken",
                        "two red: its sources do not compile: two/Sources/A.swift:1:1: error: broken",
                        "user notbuilt: it depends on lone, whose product lone (sources) does not build",
                    ]
                )
                let alone = try fleet.builds.filter { $0.contains("--product ") }.map { Swift.String($0.dropFirst("swift build --product ".count)) }
                #expect(
                    alone == [
                        "crash (tests) -c debug", "crash (tests) -c debug", "files (tests) -c debug", "files (sources) -c debug", "last (sources) -c debug",
                        "Last -c debug", "lone (sources) -c debug", "tests (tests) -c debug", "tests (sources) -c debug", "tool -c debug",
                    ]
                )
                #expect(ended.out.contains("layer of 7 built alone; 6 packages left out so far\n"))
                #expect(ended.out.contains("round 4: 4 packages, the build ended with "))
                #expect(try fleet.stage.exists("composition/logs/alone-crash-2.log"))
                #expect(try fleet.stage.text("composition/tests.jsonl").split(separator: "\n").contains(#"{"name":"tests","modules":[]}"#))
            }

            @Test
            func `each library of a fork is built with every trait on, and the first that fails is named`() async throws {
                let fleet = try Repositories.made()
                let products = ["One", "Two", "Three"].map { ".library(name: \"\($0)\", targets: [\"Log\"])" }
                try fleet.package("log", more: #"traits: ["Extra"],"#, products: [#".executable(name: "tool", targets: ["Log Tool"])"#] + products)
                try fleet.package(
                    "log",
                    targets: [#".target(name: "Log")"#, #".executableTarget(name: "Log Tool")"#],
                    more: #"traits: ["Extra"],"#,
                    products: [#".executable(name: "tool", targets: ["Log Tool"])"#] + products
                )
                _ = try await fleet.stage.repository("log", origin: "https://github.com/rule-forks/log")
                try await fleet.swift(#"case "$*" in *"--product Two "*) echo "error: no type"; exit 1;; esac"#)
                _ = try await fleet.stage.run("compose", "log", "--build", exit: 1)
                #expect(try fleet.results == ["log red: its product Two does not build with every trait on: error: no type"])
                let every = try fleet.builds.filter { $0.contains("--enable-all-traits") }
                #expect(every.count == 2)
                #expect(every.first?.hasSuffix("--enable-all-traits --product One --scratch-path \(fleet.stage.root)/composition/every-trait/log -c debug") == true)
                try fleet.stage.write("", to: "composition/packages/quiet")
                try await fleet.swift(#"case "$*" in *"--product One "*) exit 6;; esac"#)
                _ = try await fleet.stage.run("compose", "log", "--build", exit: 1)
                #expect(try fleet.results == ["log red: its product One does not build with every trait on: \(Process.Status.exited(code: 6))"])
                _ = try await fleet.stage.run("compose", "log", "--build", "--without-traits", "log")
                _ = try await fleet.stage.run("compose", "log", "--build", "--default-traits")
                #expect(try fleet.builds.filter { $0.contains("--enable-all-traits") }.count == 3)
                try await fleet.swift("exit 0")
                _ = try await fleet.stage.run("compose", "log", "--build", "--trace")
                #expect(try fleet.builds.last?.hasSuffix(" -c debug --experimental-trace-events-file \(fleet.stage.root)/composition/traces/trace-4.events") == true)
            }

            @Test
            func `--weigh writes the compiler's time for each module of each repository, the newest of each`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta")
                try await fleet.swift(
                    """
                    for word; do last=$word; done
                    weigh() { echo "{\\"time.swift-frontend.$1-$1.swift.user\\": $2}" > "$last/$3.json"; }
                    if [ -e again ]; then weigh Alpha 3 b; else : > again; weigh Alpha 1 a; weigh Beta 2 c; fails beta "Tests/Beta Tests/A.swift" torn; fi
                    """
                )
                try fleet.stage.write(#"{"time.swift-frontend.Alpha_Tests-A.swift.user": 9}"#, to: "composition/statistics/old.json")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "--build", "--weigh", exit: 1)
                let expected = [
                    #"{"name":"alpha","modules":[{"module":"Alpha","milliseconds":3000}]}"#, #"{"name":"beta","modules":[{"module":"Beta","milliseconds":2000}]}"#,
                ]
                #expect(try fleet.stage.text("composition/compile.jsonl").split(separator: "\n").map(Swift.String.init) == expected)
                let folder = "\(fleet.stage.root)/composition/statistics"
                #expect(try fleet.builds.first == "swift build --build-tests -c debug -Xswiftc -stats-output-dir -Xswiftc \(folder)")
            }

            @Test
            func `--default-traits and --deprecations-as-warnings hold for a written package and for a built one`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha", more: #"traits: ["Extra"],"#)
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try fleet.package("alpha-more", targets: [#".target(name: "Alpha")"#])
                try await fleet.swift("exit 0")
                func written(_ options: Swift.String...) async throws -> Swift.String {
                    let command = ["compose", "alpha", "beta", "alpha-more"] + options
                    _ = try await fleet.stage.run(command, exit: 0)
                    return try ["composition", "composition/packages/alpha", "composition/packages/beta"].map { try fleet.stage.text("\($0)/Package.swift") }.joined()
                }
                let every = try await written()
                let defaults = try await written("--default-traits")
                let lenient = try await written("--deprecations-as-warnings")
                #expect(Swift.Set([every, defaults, lenient]).count == 3)
                #expect(try await written("--build") == every)
                #expect(try fleet.results.contains { $0.hasPrefix("alpha-more excepted: alpha also declares its target") })
                #expect(try await written("--build", "--default-traits") == defaults)
                #expect(try await written("--build", "--deprecations-as-warnings") == lenient)
            }

            @Test
            func `--trace gives each swift build a file of its own`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta")
                try fleet.stage.write("old", to: "composition/traces/trace-9.events")
                try await fleet.swift(
                    """
                    for word; do last=$word; done
                    echo "$2" > "$last"
                    [ -e again ] || { : > again; fails beta "Tests/Beta Tests/A.swift" torn; }
                    """
                )
                _ = try await fleet.stage.run("compose", "alpha", "beta", "--build", "--trace", exit: 1)
                let folder = "\(fleet.stage.root)/composition/traces"
                #expect(try fleet.builds == (1...2).map { "swift build --build-tests -c debug --experimental-trace-events-file \(folder)/trace-\($0).events" })
                #expect(try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() == ["trace-1.events", "trace-2.events"])
                #expect(try fleet.stage.text("composition/traces/trace-1.events") == "--build-tests\n")
            }

            @Test
            func `a trace that cannot be written is left out, and the build goes on`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try await fleet.swift(#"rm -rf traces; : > traces; [ -e again ] || { : > again; fails alpha "Tests/Alpha Tests/A.swift" torn; }"#)
                let ended = try await fleet.stage.run("compose", "alpha", "--build", "--trace", exit: 1)
                #expect(ended.out.contains("the trace of build 2 is left out: "))
                #expect(try fleet.builds.last == "swift build --build-tests -c debug")
                #expect(try fleet.results == ["alpha red: its tests do not compile: alpha/Tests/Alpha Tests/A.swift:1:1: error: torn"])
            }

            @Test
            func `--weigh says which weights it leaves out`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try await fleet.swift("mkdir -p statistics/odd.json")
                let odd = try await fleet.stage.run("compose", "alpha", "--build", "--weigh")
                #expect(odd.out.contains("the weights of odd.json are left out: "))
                try await fleet.swift("rm -rf statistics; : > statistics")
                let none = try await fleet.stage.run("compose", "alpha", "--build", "--weigh")
                #expect(none.out.contains("the weights of this round are left out: "))
            }

            @Test
            func `the folder of weights is made, and one that cannot be made is left out`() throws {
                let stage = try Stage()
                try stage.write("", to: "file")
                var counted: Swift.Set<Swift.String> = []
                #expect(Compose.measured(in: "\(stage.root)/file", counted: &counted).isEmpty)
                #expect(Compose.measured(in: "\(stage.root)/new", counted: &counted).isEmpty)
                #expect(try stage.exists("new"))
                #expect(counted.isEmpty)
            }

            @Test
            func `--test gives each repository the result of its own tests`() async throws {
                let fleet = try Repositories.made()
                for name in ["fails", "hangs", "passes", "quiet", "slow", "without"] { try fleet.package(name) }
                try fleet.package("bare", targets: [#".target(name: "Bare")"#])
                try await fleet.swift(
                    """
                    mkdir -p .build/out/Products/Other
                    echo 'if [ $# = 0 ]; then echo "Executed 2 tests, with 0 failures"; else echo "Test run with 3 tests passed"; fi' | runner passes
                    echo '[ $# = 0 ] || { echo "✘ Test a() failed"; exit 1; }' | runner fails
                    echo '[ $# = 0 ] || exit 4' | runner quiet
                    echo 'sleep 60' | runner hangs
                    echo '[ $# = 0 ] || sleep 60' | runner slow
                    """
                )
                let names = ["bare", "fails", "hangs", "passes", "quiet", "slow", "without"]
                let ended = try await fleet.stage.run(["compose"] + names + ["--test", "--test-timeout", "2", "--without-tests", "without", "--platform", "wasm"], exit: 1)
                let results = try fleet.results
                #expect(results.count == 7)
                #expect(results[0] == "bare green: it builds; it has no tests")
                #expect(results[1].hasPrefix("fails red: a test fails: ✘ Test a() failed"))
                #expect(results[2] == "hangs red: its tests did not end within 2 s")
                #expect(results[3] == "passes green (5): its tests pass")
                #expect(results[4].hasPrefix("quiet red: a test fails: the test runner ended with \(Process.Status.exited(code: 4)): "))
                #expect(results[5] == "slow red: its tests did not end within 2 s")
                #expect(results[6] == "without excepted: --without-tests leaves its tests out")
                #expect(ended.out.contains("\npasses: green, 5 tests: its tests pass\n"))
                #expect(try fleet.stage.text("composition/results.jsonl").split(separator: "\n").allSatisfy { $0.contains(#""platform":"wasm""#) })
                #expect(ended.out.contains("\nbare: green: it builds; it has no tests\n"))
                #expect(try fleet.stage.exists("composition/logs/test-hangs.log"))
                #expect(try fleet.stage.text("composition/logs/test-passes.log") == "Executed 2 tests, with 0 failures\nTest run with 3 tests passed\n")
            }

            @Test
            func `--with-tests gives the tested repository a result and no other, and a runner that was not built is a failure`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try fleet.package("beta")
                try fleet.package("gamma", taking: [Repositories.address("gone")])
                try await fleet.swift("mkdir -p .build/out/Products/Debug-linux")
                try fleet.stage.write("", to: "composition/checkouts/gone/README.md")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "gamma", "--test", "--with-tests", "alpha", "--with-tests", "gamma", exit: 1)
                let results = try fleet.results
                #expect(results.count == 2)
                #expect(results.first?.hasPrefix("alpha red: a test fails: rule: error: the build wrote no test runner of alpha-composed") == true)
                #expect(results.last == "gamma notrun: it takes \(Compose.Reading.unreadable)")
                #expect(try fleet.stage.text("composition/logs/test-alpha.log") == "rule: error: the build wrote no test runner of alpha-composed\n")
                _ = try await fleet.stage.run("compose", "alpha", "beta", "gamma", "--build", "--with-tests", "beta")
                #expect(try fleet.results == ["beta green: it builds; its tests were not run"])
                let ended = try await fleet.stage.run("compose", "beta", "gamma", "--build", exit: 1)
                #expect(ended.out.contains("left out: gamma: it takes \(Compose.Reading.unreadable)\n"))
                #expect(try fleet.results == ["beta green: it builds; its tests were not run", "gamma notrun: it takes \(Compose.Reading.unreadable)"])
            }

            @Test
            func `a test run in which nothing could be built keeps the verdicts of the build`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha")
                try await fleet.swift("fails alpha Sources/Alpha/Alpha.swift broken")
                _ = try await fleet.stage.run("compose", "alpha", "--test", exit: 1)
                #expect(try fleet.results == ["alpha red: its sources do not compile: alpha/Sources/Alpha/Alpha.swift:1:1: error: broken"])
            }

            @Test
            func `a repository of the fleet that the list does not name is cloned and added, and the original of a fork is replaced`() async throws {
                let fleet = try Repositories.made()
                let root = fleet.stage.root
                try fleet.package("alpha", taking: [Repositories.address("beta"), "https://github.com/rule-forks/log"])
                try fleet.package("beta", in: "remote/rule-codes/")
                try fleet.package("gamma", in: "remote/rule-codes/")
                try fleet.package("log", in: "remote/rule-forks/")
                try fleet.package("log", targets: [#".target(name: "Original", path: "Sources")"#], in: "composition/checkouts/")
                for folder in ["rule-codes/beta", "rule-codes/gamma", "rule-forks/log"] { _ = try await fleet.stage.repository("remote/\(folder)") }
                _ = try await fleet.stage.repository("composition/checkouts/log", origin: "https://github.com/apple/log")
                try await fleet.swift("exit 0")
                let redirect = ["GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "url.file://\(root)/remote/.insteadOf", "GIT_CONFIG_VALUE_0": "https://github.com/"]
                let ended = try await fleet.stage.run("compose", "alpha", "gamma", "--build", "--with-tests", "alpha", environment: redirect)
                #expect(ended.out.contains("added: beta: the list does not name it; taken from its address by alpha\n"))
                #expect(ended.out.contains("added: log: the list does not name it; taken from its address by alpha\n"))
                #expect(ended.out.contains("round 1: 4 packages, "))
                #expect(try fleet.stage.text("composition/checkouts/log/Package.swift").contains(#""Log""#))
                let refused = try await fleet.stage.run("compose", "delta", exit: 2, environment: redirect)
                #expect(refused.err.hasPrefix("rule codes compose: cannot clone https://github.com/rule-codes/delta: "))
            }

            @Test
            func `a list that gives the original of a fork says so on standard error`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha", taking: ["https://github.com/rule-forks/log"])
                try fleet.package("log")
                _ = try await fleet.stage.repository("log", origin: "https://github.com/apple/log")
                try await fleet.swift("exit 9")
                let ended = try await fleet.stage.run("compose", "alpha", "log")
                #expect(ended.err.hasPrefix("rule codes compose: log: \(fleet.stage.root)/log is a checkout of apple/log, and alpha takes rule-forks/log: "))
            }

            @Test
            func `a repository that cannot be added stops a run that leaves nothing out`() async throws {
                let fleet = try Repositories.made()
                try fleet.package("alpha", taking: [Repositories.address("gone")])
                try await fleet.swift("exit 9")
                try fleet.stage.write("", to: "composition/checkouts/gone/README.md")
                let ended = try await fleet.stage.run("compose", "alpha", exit: 2)
                #expect(ended.err.hasPrefix("rule codes compose: cannot add gone, taken from its address by alpha: "))
                for name in ["./gone", ".gone", "a/b"] {
                    let refused = try await fleet.stage.run("compose", name, exit: 2)
                    #expect(refused.err == "rule codes compose: \(name) is neither a directory nor the name of a repository\n")
                }
            }

            @Test(arguments: [true, false])
            func `xcodebuild names each project whose command fails, and tries the scheme without its suffix`(hasSuffix: Swift.Bool) async throws {
                let fleet = try Repositories.made()
                for name in ["alpha", "gamma", "whole"] { try fleet.package(name) }
                try fleet.package("beta", taking: [Repositories.address("alpha")])
                try await fleet.swift("exit 9")
                try fleet.stage.tool(
                    "xcodebuild",
                    """
                    case "$*" in *"-scheme composition\(hasSuffix ? "-Package" : "") "*) ;; *) echo "xcodebuild: error: does not contain a scheme named x"; exit 65;; esac
                    echo "$PWD/packages/gamma/Tests/Gamma Tests/A.swift:1:1: error: torn"
                    echo "The following build commands failed:"
                    echo "	SwiftCompile normal arm64 (in target 'Alpha' from project 'alpha')"
                    echo "	SwiftCompile normal arm64 (in target 'Gamma Tests' from project 'gamma')"
                    echo "	Ld normal (in target 'Other' from project 'other')"
                    echo "(3 failures)"
                    exit 65
                    """
                )
                let root = fleet.stage.root
                await #expect(processExitsWith: .success) { [root = root as Swift.String, hasSuffix = hasSuffix as Swift.Bool] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Stage.enter(root)
                        let names = ["alpha", "beta", "gamma", "whole"]
                        let release = Compose(repositories: names.map { "\(root)/\($0)" }, build: true, xcodebuild: true, configuration: hasSuffix ? "release" : "debug")
                        let directory = try Compose.directory("\(root)/composition")
                        let results = try await release.built(try await release.members(under: directory), in: directory)
                        #expect(
                            results.map { "\($0.name) \($0.state.rawValue): \($0.detail)" } == [
                                "alpha red: a build command fails: SwiftCompile normal arm64 (in target 'Alpha' from project 'alpha')",
                                "beta notbuilt: it depends on alpha, whose build fails",
                                "gamma red: its tests do not compile: gamma/Tests/Gamma Tests/A.swift:1:1: error: torn",
                                "whole green: it builds; its tests were not run",
                            ]
                        )
                    }
                }
                let calls = try fleet.stage.calls.filter { $0.hasPrefix("xcodebuild") }
                #expect(calls.count == (hasSuffix ? 1 : 2))
                #expect(
                    calls.last == "xcodebuild -scheme composition\(hasSuffix ? "-Package" : "") -destination platform=macOS -configuration "
                        + "\(hasSuffix ? "Release" : "Debug") -derivedDataPath \(root)/composition/.xcodebuild -skipMacroValidation "
                        + "-skipPackagePluginValidation build-for-testing"
                )
            }

            @Test
            func `a line of xcodebuild with no project, or one cut short, names none`() {
                let lines = [
                    "The following build commands failed:", "\tLd normal", "\tLd (for 'c')", "\tLd (in target 'A' from project ')", "\tLd (in target 'A' from project 'a",
                    "\tLd (in target 'A' from project 'b')",
                ]
                #expect(Compose.failedCommands(in: lines.joined(separator: "\n")).map(\.project) == ["b"])
                #expect(Compose.failedCommands(in: "\tLd (in target 'A' from project 'b')").isEmpty)
            }

            @Test
            func `a member that is not of the build is no failure of it, and what leaves takes its users along`() {
                var build = Compose.Build()
                let members = [Compose.member("atom"), Compose.member("user", depending: ["atom"])]
                build.absorb([.init(member: "stray", inTests: false, message: "x")], among: members)
                #expect(build.verdicts.isEmpty && build.removed.isEmpty)
                let refused = build.refuse(in: "error: 'atom' is odd\nnote: x\nerror: 'stray': no\n", among: members)
                let parted = build.part(in: "error: 'atom' and x", among: members)
                #expect(!refused && !parted)
                build.untested = ["atom"]
                build.absorb([.init(member: "atom", inTests: true, message: "again")], among: members)
                #expect(build.verdicts.map { "\($0.member) \($0.detail)" } == ["atom its sources do not compile: again", "user it depends on atom, whose sources do not compile"])
                #expect(build.kept(members).isEmpty)
            }

            @Test
            func `a second crash of the same repository is no reason to build again`() {
                var build = Compose.Build()
                let crash = Fleet.Composition.Failure(member: "atom", inTests: false, message: "\(Fleet.Composition.Failure.crash)atom: x")
                let crashed = [[.init(member: "atom", inTests: false, message: "error")], [crash], [crash]].map { build.crashed(first: $0) }
                #expect(crashed == [false, true, false])
                #expect(build.crashes == ["atom": crash.message])
                build.say("atom", .red, "first")
                build.say("atom", .green, "second")
                #expect(build.verdicts.map(\.detail) == ["first"])
            }

            @Test
            func `work that throws gives its own error, and a thread that is gone a named one`() async {
                await #expect(throws: Fleet.Error.process("own")) { try await Compose.blocking { () throws(Fleet.Error) in throw .process("own") } }
                #expect("\(Compose.refusal(.left(.shutdown)))".hasPrefix("the thread did not run the work: "))
            }

            @Test
            func `an error names what was tried, the file or folder and the cause`() async throws {
                let stage = try Stage()
                try stage.write("", to: "file")
                let file = "\(stage.root)/file"
                func said(_ body: () throws(Fleet.Error) -> Swift.Void) -> Swift.String {
                    do throws(Fleet.Error) { try body() } catch { return "\(error)" }
                    return ""
                }
                #expect(said { () throws(Fleet.Error) in _ = try Compose.path("a\0b") }.contains(" is not a path: "))
                #expect(said { () throws(Fleet.Error) in try Compose.make("\(file)/a") }.hasPrefix("cannot create \(file)/a: "))
                #expect(said { () throws(Fleet.Error) in try Compose.write("", at: "\(file)/a") }.hasPrefix("cannot write \(file)/a: "))
                let gone = try Compose.path("\(stage.root)/gone")
                #expect(said { () throws(Fleet.Error) in _ = try Compose.canonical(gone) }.hasPrefix("cannot resolve \(stage.root)/gone: "))
                #expect(Compose.sha(of: Compose.member("atom")) == nil)
                #expect(Compose.original(at: stage.root) == nil)
            }

            @Test
            func `tests are listed by the suite's own runner, and by none when it fails or was not built`() async throws {
                let stage = try Stage()
                let directory = File.Directory(try Compose.path(stage.root))
                func listed() async throws -> [Swift.String] {
                    try await Compose().listed(by: "a", in: directory, log: "\(stage.root)/log", timeout: .seconds(30))
                }
                #expect(try await listed().isEmpty)
                try await stage.program("#!/bin/sh\necho \"A.b/c()\"\necho 'no test'\n[ ! -e fail ]\n", at: ".build/out/Products/debug/a-test-runner")
                #expect(try await listed() == ["A.b/c()"])
                try stage.write("", to: "fail")
                #expect(try await listed().isEmpty)
            }

            @Test
            func `a run that a limit ends says which limit, with the time its output stood still`() async throws {
                let stage = try Stage()
                let directory = File.Directory(try Compose.path(stage.root))
                let late = try await Compose().run(
                    ["sh", "-c", "echo x; sleep 60"],
                    shown: "loop",
                    in: directory,
                    log: "\(stage.root)/late",
                    timeout: .seconds(3),
                    silence: .seconds(60)
                )
                #expect(late.status != .exited(code: 0))
                #expect(late.text.hasSuffix("\n\(Compose.expired)3 s reached\n"))
                #expect(try stage.text("late").hasPrefix("$ loop\nx\n"))
                #expect(Compose.running(of: "late") == "late.running")
                #expect(try stage.exists("late.running"))
                let quick = try await Compose(mirrors: directory.path).run(
                    ["sh", "-c", "echo \"$SWIFTPM_MIRROR_CONFIG\"; exit 3"],
                    shown: "quick",
                    in: directory,
                    log: "\(stage.root)/quick",
                    timeout: .seconds(30)
                )
                #expect(quick.status == .exited(code: 3))
                #expect(try stage.text("quick") == "$ quick\n\(directory.path)\n\n\(Process.Status.exited(code: 3))\n")
            }
        }
    }
#endif
