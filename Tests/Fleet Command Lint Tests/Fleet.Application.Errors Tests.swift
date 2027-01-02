#if Command
    import Fleet_Command_Test_Support
    import Command
    import File_System
    import JSON
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Errors Tests` {
        typealias Found = Fleet.Application.Errors.Found

        static func targets() throws -> [Fleet.Application.Errors.Target] {
            Fleet.Application.Errors.Target.ordered(
                try JSON.parse(
                    """
                    {"targets": [
                    {"name": "High Tests", "type": "test", "dependencies": [{"byName": ["High", null]}]},
                    {"name": "High", "type": "regular", "dependencies": [{"byName": ["Low", null]}, {"product": ["Other", "other", null, null]}]},
                    {"name": "Low", "type": "regular", "dependencies": []},
                    {"name": "Side", "type": "regular", "dependencies": []},
                    {"name": "Free", "type": "regular", "dependencies": []},
                    {"name": "Free Tests", "type": "test", "dependencies": [{"target": ["Free", null]}]},
                    {"name": "Tool", "type": "plugin", "dependencies": []}
                    ]}
                    """
                )
            )
        }

        @Test func `each target comes after the ones below it, and a plugin is left out`() throws {
            #expect(try Self.targets().map(\.name) == ["Low", "Side", "Free", "High", "Free Tests", "High Tests"])
        }

        @Test func `errors in two targets and in a test target are named in one run, and what stands on a broken target is not judged`() async throws {
            let low = "2\t\u{1B}[1m/p/Sources/Low/Low.swift:1:28: \u{1B}[0m\u{1B}[0;1;31merror: \u{1B}[0m\u{1B}[1mcannot convert return expression"
            let side = "error: /p/Sources/Side/Side.swift:1:8 unable to resolve module dependency: 'Missing'\nerror: SwiftDriver Side normal arm64 failed"
            let tests = "/p/Tests/Free Tests/Free Tests.swift:3:34: error: cannot convert value of type 'Int'"
            var asked: [Swift.String?] = []
            let found = try await Found(try Self.targets(), root: "/p") { target throws(Fleet::Fleet.Error) in
                asked.append(target)
                switch target {
                case nil: return (1, "0\t[1 / 9] Other\n7\t[4 / 9] Low\n8\t\(side)")
                case "Low": return (1, "\(low)\n\(low)")
                case "Side": return (1, side)
                case "Free Tests": return (1, tests)
                default: return (0, "")
                }
            }
            #expect(asked == [nil, "Low", "Free", "Free Tests"])
            #expect(
                found.lines == [
                    "Sources/Side/Side.swift:1:8: unable to resolve module dependency: 'Missing'",
                    "Sources/Low/Low.swift:1:28: cannot convert return expression",
                    "Tests/Free Tests/Free Tests.swift:3:34: cannot convert value of type 'Int'",
                    "High: not judged, because Low below it does not compile",
                    "High Tests: not judged, because High below it does not compile",
                    "3 errors in 6 targets, 2 not judged, in 0 s, 7 s of them before the first target of the package",
                ]
            )
        }

        @Test func `a build that passes is not repeated, and one that fails without a named file is no clean one`() async throws {
            let clean = try await Found(try Self.targets(), root: "/p") { target throws(Fleet::Fleet.Error) in
                #expect(target == nil)
                return (0, "")
            }
            #expect(clean.isClean)
            let failed = try await Found(try Self.targets(), root: "/p") { target throws(Fleet::Fleet.Error) in (target == nil ? 1 : 0, "") }
            #expect(failed.errors == ["each target compiles by itself, and the build of all of them exited with 1"])
        }

        @Test func `when the time to name further errors ends, the errors found so far and each target not looked at are named`() async throws {
            var minutes = 0
            let bound = Found.Bound { .seconds(minutes * 60) }
            var asked: [Swift.String?] = []
            let found = try await Found(try Self.targets(), root: "/p", bound: bound) { target throws(Fleet::Fleet.Error) in
                asked.append(target)
                guard target != nil else { return (1, "/p/Sources/Side/Side.swift:1:8: error: no module 'Missing'") }
                minutes += 6
                return (0, "")
            }
            #expect(asked == [nil, "Low", "Free"])
            #expect(found.errors == ["Sources/Side/Side.swift:1:8: no module 'Missing'"])
            #expect(
                found.unjudged == ["High", "Free Tests", "High Tests"].map { "\($0): not looked at, because the time to name further errors ended" }
            )
            #expect(!found.isClean)
        }

        @Test func `naming further errors ends ten minutes after the failed build, and not later than 25 after the start`() {
            let bound = Found.Bound { .zero }
            #expect(bound.lastSecond(failed: .seconds(480)) == 1080)
            #expect(bound.lastSecond(failed: .seconds(1200)) == 1500)
        }

        static func member(
            _ name: Package.Name,
            on below: [(package: Package.Name, product: Package.Product.Name)] = [],
            with more: [Package.Manifest.Target] = []
        ) -> Fleet::Fleet.Composition.Member {
            let source = Package.Target.Name(_unchecked: "\(name) source")
            return .init(
                name: name,
                checkout: File.Directory("/checkouts/member"),
                entries: ["Package.swift", "Sources", "Tests"],
                manifest: .init(
                    name: name,
                    toolsVersion: .init(major: 6, minor: 4, patch: 0),
                    dependencies: below.map { .init(source: .fileSystem(identity: .init("\($0.package)"), path: "/checkouts/member")) },
                    products: [.init(name: .init(_unchecked: "\(name) product"), kind: .library(.automatic), targets: [source])],
                    targets: [
                        .init(name: source, kind: .regular, dependencies: below.map { .product(name: $0.product, package: $0.package) }),
                        .init(name: "Shared Tests", kind: .test, dependencies: [.target(name: source)]),
                    ] + more
                )
            )
        }

        @Test func `an error in each of two users of a changed package is named in one run`() async throws {
            let composition = try Fleet::Fleet.Composition([
                Self.member("server", on: [("changed", "changed product")]),
                Self.member("tool", on: [("changed", "changed product")]),
                Self.member("changed"),
                Self.member("other"),
            ])
            let targets = Fleet.Application.Errors.Target.ordered(composition, judging: ["changed", "server", "tool"])
            #expect(
                targets.map(\.name) == [
                    "changed source", "changed-Shared Tests", "server source", "tool source", "server-Shared Tests", "tool-Shared Tests",
                ]
            )
            let server = "/c/packages/server/Sources/server source/A.swift:3:9: error: value of type 'Changed' has no member 'old'"
            let tool = "/c/packages/tool/Sources/tool source/B.swift:7:1: error: missing argument for parameter 'new' in call"
            let found = try await Found(targets, root: "/c/packages") { target throws(Fleet::Fleet.Error) in
                switch target {
                case nil, "server source": (1, server)
                case "tool source": (1, tool)
                default: (0, "")
                }
            }
            #expect(
                found.errors == [
                    "server/Sources/server source/A.swift:3:9: value of type 'Changed' has no member 'old'",
                    "tool/Sources/tool source/B.swift:7:1: missing argument for parameter 'new' in call",
                ]
            )
            #expect(found.unjudged.count == 2)
        }

        @Test func `a manifest that names a changed package by address or by folder is a user`() {
            #expect(Found.names(any: ["sql"], in: #".package(url: "https://github.com/rule-codes/SQL.git", branch: "main"),"#))
            #expect(Found.names(any: ["sql"], in: ".package(\n    url: \"https://github.com/rule-codes/sql\",\n    branch: \"main\")"))
            #expect(Found.names(any: ["sql"], in: #".package(path: "../sql")"#))
            #expect(!Found.names(any: ["sql"], in: #".package(url: "https://github.com/rule-codes/sql-lite", branch: "main")"#))
            #expect(Found.names(any: ["sql"], in: #".package(name: "a", url: "https://github.com/rule-codes/a"), .package(name: "SQL", path: "../sql")"#))
            #expect(!Found.names(any: ["sql"], in: #".package(name: "sql"), .target(name: "A", path: "../sql")"#))
            #expect(!Found.names(any: ["sql"], in: #".target(name: "A", path: "../sql")"#))
            #expect(!Found.names(any: ["sql"], in: #".package(id: "a.sql", from: "1.0.0")"#))
            #expect(!Found.names(any: ["sql"], in: #".product(name: "SQL", package: "sql")"#))
        }
    }

    extension `Fleet.Application.Errors Tests` {
        @Test func `targets that stand on each other come last, as they are listed, and a stated folder is kept`() throws {
            let dump = #"""
                {"targets": [
                {"name": "A", "type": "regular", "dependencies": [{"byName": ["B", null]}]},
                {"name": "B", "type": "regular", "dependencies": [{"byName": ["A", null]}], "path": "Code/B"},
                {"name": "C", "type": "regular"}
                ]}
                """#
            let targets = Fleet.Application.Errors.Target.ordered(try JSON.parse(dump))
            #expect(targets.map(\.name) == ["C", "A", "B"])
            #expect(targets.map(\.folder) == ["Sources/C", "Sources/A", "Code/B"])
            #expect(targets.map(\.below) == [[], ["B"], ["A"]])
            #expect(Fleet.Application.Errors.Target.ordered(try JSON.parse("{}")).isEmpty)
        }

        @Test func `the command takes changed packages, the folders of their users and a place for the composition`() throws {
            let errors = try Command.parse(Fleet.Application.Errors.self, from: ["a", "b", "--among", "..", "--among", "c", "--into", "d"], initial: .init())
            #expect(errors.repositories == ["a", "b"])
            #expect(errors.among == ["..", "c"])
            #expect(errors.into == "d")
            #expect(Fleet.Application.Errors().into == "composition")
            #expect(Fleet.Application.Errors.configuration.name == "errors")
        }

        @Test func `in a composition a dependency by name counts, and one the composition does not hold does not`() throws {
            let leaf = Package.Manifest.Target(
                name: "Leaf",
                kind: .regular,
                dependencies: [.byName("changed source"), .byName("Elsewhere"), .target(name: "Gone"), .product(name: "P", package: "outside")]
            )
            let member = Self.member("changed", with: [leaf])
            let targets = Fleet.Application.Errors.Target.ordered(try Fleet::Fleet.Composition([member]), judging: ["changed"])
            #expect(targets.first { $0.name == "Leaf" }?.below == ["changed source"])
        }

        @Test func `a target whose build names no file is an error by its exit code, and nothing stands on it`() async throws {
            let found = try await Found(try Self.targets(), root: "/p") { target throws(Fleet::Fleet.Error) in (target == nil ? 1 : target == "Low" ? 4 : 0, "") }
            #expect(found.errors == ["Low: its build exited with 4 and named no file"])
            #expect(found.unjudged.count == 2)
        }

        @Test func `a target below a broken one that only the time kept from judging leaves no clean build`() async throws {
            var minutes = 0
            let bound = Found.Bound { .seconds(minutes * 60) }
            let found = try await Found(try Self.targets(), root: "/p", bound: bound) { target throws(Fleet::Fleet.Error) in
                minutes += target == nil ? 0 : 10
                return (target == nil ? 7 : 0, "")
            }
            #expect(found.errors == ["the build of all targets exited with 7 and named no file"])
            #expect(found.unjudged.count == 5)
        }

        @Test func `only an error of the compiler with a place is read, from the package or from outside it`() {
            let text = """
                12\t/p/Sources/A/A.swift:1:2: error: first
                /elsewhere/B.swift:3:4: error: second
                /p/Sources/A/A.swift:1:2: error: first
                /p/Sources/A/A.swift:1:2: warning: third
                error: /p/Sources/C/C.swift has no place
                error: /p/Sources/C/C.swift:12:x no column
                error: /p/Sources/C/C.swift:12:3
                error: /p/Sources/D E/D.swift:5:6 a: b  c
                error: fatalError
                """
            #expect(Found.errors(in: text, root: "/p") == ["Sources/A/A.swift:1:2: first", "/elsewhere/B.swift:3:4: second", "Sources/D E/D.swift:5:6: a: b  c"])
        }

        @Test func `the part of the dependencies ends at the first step that names a target`() throws {
            let targets = try Self.targets()
            #expect(Found.dependencies(in: "3\t[1 / 9] Other\nLow\n5\t[2 / 9 Low\n9\t[3 / 9] Low-product\n", targets: targets) == 9)
            #expect(Found.dependencies(in: "3\t[1 / 9] Other\n", targets: targets) == nil)
        }

        @Test func `a repository is known by the last part of its address, and a name without one by itself`() {
            #expect(["https://github.com/rule-codes/SQL.git", "/a/b/Json", "sql", ""].map(Found.name) == ["sql", "json", "sql", ""])
        }

        @Test func `a result says its counts and seconds, and is clean only without errors and with every target judged`() {
            #expect(Found(targets: 2, seconds: 3).lines == ["0 errors in 2 targets, 0 not judged, in 3 s"])
            #expect(Found(targets: 2).isClean)
            #expect(!Found(errors: ["a"]).isClean)
            #expect(!Found(unjudged: ["a"]).isClean)
        }

        @Test(.bug("https://github.com/rule-codes/Issues/issues/442")) func `a bound made from a start reads the clock of the machine`() {
            #expect(Found.Bound(started: Swift.ContinuousClock.now).elapsed() >= .zero)
        }
    }

    #if !os(Windows)
        extension `Fleet.Application.Errors Tests` {
            static func scene() async throws -> Scene {
                let scene = try Scene()
                try await scene.program(
                    "swift",
                    """
                    case "$1" in
                    package) echo 'warning: a line before'; [ -e Dump.json ] && cat Dump.json || exit 3 ;;
                    *)
                      echo "$(basename "$PWD"): $*" >> '\(scene.root)/asked'
                      name=whole
                      while [ $# -gt 0 ]; do [ "$1" = --target ] && name=$2; shift; done
                      [ -e "$name.log" ] || exit 0
                      cat "$name.log"; exit 1 ;;
                    esac
                    """
                )
                return scene
            }

            static func ended(
                _ scene: Scene,
                with code: ExitTest.Condition,
                in folder: Swift.String = "kit",
                of repositories: [Swift.String] = [],
                among: [Swift.String] = []
            ) async throws -> (out: Swift.String, err: Swift.String) {
                let result = await #expect(processExitsWith: code, observing: [\.standardOutputContent, \.standardErrorContent]) {
                    [scene = scene as Scene, folder = folder as Swift.String, repositories = repositories as [Swift.String], among = among as [Swift.String]] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("\(folder)")
                        var errors = Fleet.Application.Errors(repositories: repositories, among: among, into: "../composition")
                        try await errors.run()
                    }
                }
                let ended = try #require(result)
                return (Swift.String(decoding: ended.standardOutputContent, as: UTF8.self), Swift.String(decoding: ended.standardErrorContent, as: UTF8.self))
            }

            static let dump = #"{"targets": [{"name": "Kit", "type": "regular"}, {"name": "Kit Tests", "type": "test", "dependencies": [{"byName": ["Kit", null]}]}]}"#

            static func counted(_ out: Swift.String) -> [Swift.String] {
                out.split(separator: "\n").map { Swift.String($0).replacing(/in [0-9]+ s$/, with: "in some s") }
            }

            @Test(.hang) func `the package and its package of tests are both judged, and an error ends with 1`() async throws {
                let scene = try await Self.scene()
                defer { scene.remove() }
                for folder in ["kit", "kit/Tests"] {
                    try scene.write("", at: "\(folder)/Package.swift")
                    try scene.write(Self.dump, at: "\(folder)/Dump.json")
                }
                #expect(Self.counted(try await Self.ended(scene, with: .exitCode(0)).out) == Swift.Array(repeating: "0 errors in 2 targets, 0 not judged, in some s", count: 2))
                let root = try await scene.run(["pwd", "-P"], in: "kit")
                try scene.write("\(root)/Sources/Kit/Kit.swift:1:2: error: no\n", at: "kit/whole.log")
                try scene.write("", at: "asked")
                let ended = try await Self.ended(scene, with: .exitCode(1))
                #expect(
                    Self.counted(ended.out) == [
                        "Sources/Kit/Kit.swift:1:2: no", "Kit Tests: not judged, because Kit below it does not compile", "1 errors in 2 targets, 1 not judged, in some s",
                        "0 errors in 2 targets, 0 not judged, in some s",
                    ]
                )
                let whole = Fleet.Application.Test.Limits.build.joined(separator: " ")
                #expect(try scene.text("asked") == "kit: \(whole)\nTests: \(whole)\n")
                #expect(ended.err.contains("rule codes errors: swift \(whole) in .\n"))
            }

            @Test(.hang) func `a target is built by itself with the arguments of the whole build`() async throws {
                let scene = try await Self.scene()
                defer { scene.remove() }
                try scene.write("", at: "kit/Package.swift")
                try scene.write(Self.dump, at: "kit/Dump.json")
                try scene.write("error: link failed\n", at: "kit/whole.log")
                let ended = try await Self.ended(scene, with: .exitCode(1))
                #expect(Self.counted(ended.out).first == "each target compiles by itself, and the build of all of them exited with 1")
                let whole = Fleet.Application.Test.Limits.build
                let alone = (["build", "--target", "Kit"] + whole.dropFirst(2)).joined(separator: " ")
                #expect(try scene.text("asked").split(separator: "\n").dropFirst().first == "kit: \(alone)")
            }

            @Test(.hang) func `a manifest that cannot be read, a folder that is not there and --among alone are refused`() async throws {
                let scene = try await Self.scene()
                defer { scene.remove() }
                try scene.write("", at: "kit/Package.swift")
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("kit")
                        func said() async -> Swift.String {
                            var errors = Fleet.Application.Errors()
                            do throws(Fleet.Error) { try await errors.run() } catch { return "\(error)" }
                            return ""
                        }
                        #expect(await said() == "swift package dump-package in . exited with 3")
                        try scene.write("{no JSON", at: "kit/Dump.json")
                        #expect(await said().hasPrefix("swift package dump-package in . wrote no JSON: "))
                    }
                }
                var alone = Fleet.Application.Errors(among: [".."])
                await #expect(throws: Fleet.Error.configuration("--among goes with a changed package")) { try await alone.run() }
                await #expect(throws: Fleet.Error.self) { try await Found(in: "\(scene.root)/none") }
                #expect(throws: Fleet.Error.self) { try Found.users(of: [], among: ["\(scene.root)/bin/swift"]) }
                let unknown = await #expect(throws: Fleet.Error.self) { try await Found(of: ["./none"], among: [], into: "\(scene.root)/composition") }
                #expect(unknown == .configuration("./none is neither a directory nor the name of a repository"))
            }

            @Test(.hang) func `a changed package and those in a folder that name it are judged in one composition`() async throws {
                let scene = try await Self.scene()
                defer { scene.remove() }
                let swift = try await scene.run(["sh", "-c", "command -v swift"])
                try await scene.program(
                    "swift",
                    """
                    case "$*" in
                    *"build --build-tests"*) echo "$PWD/packages/user/Sources/User/User.swift:1:2: error: no"; exit 1 ;;
                    "build --target "*) echo "$*" >> '\(scene.root)/asked' ;;
                    *) exec '\(swift)' "$@" ;;
                    esac
                    """
                )
                func manifest(_ name: Swift.String, _ target: Swift.String, on below: Swift.String) -> Swift.String {
                    """
                    // swift-tools-version: 6.0
                    import PackageDescription
                    let package = Package(name: "\(name)", products: [.library(name: "\(target)", targets: ["\(target)"])], \(below))
                    """
                }
                try scene.write(manifest("low", "Low", on: "targets: [.target(name: \"Low\")]"), at: "low/Package.swift")
                try scene.write("let low = 1\n", at: "low/Sources/Low/Low.swift")
                let below = "dependencies: [.package(path: \"../../low\")], targets: [.target(name: \"User\", dependencies: [.product(name: \"Low\", package: \"low\")])]"
                try scene.write(manifest("user", "User", on: below), at: "fleet/user/Package.swift")
                try scene.write("let user = 1\n", at: "fleet/user/Sources/User/User.swift")
                try scene.write(manifest("other", "Other", on: "targets: [.target(name: \"Other\")]"), at: "fleet/other/Package.swift")
                try scene.write("a note", at: "fleet/notes/README.md")
                let bare = "dependencies: [.package(path: \"../../low\")], targets: []"
                try scene.write(manifest("bare", "Bare", on: bare).replacing(#".library(name: "Bare", targets: ["Bare"])"#, with: ""), at: "fleet/bare/Package.swift")
                #expect(try Found.users(of: ["\(scene.root)/low"], among: ["\(scene.root)/fleet"]).map { Found.name($0) } == ["bare", "user"])
                #expect(try Found.users(of: ["user"], among: ["\(scene.root)/fleet"]).isEmpty)
                let ended = try await Self.ended(scene, with: .exitCode(1), in: "low", of: ["."], among: ["../fleet"])
                #expect(Self.counted(ended.out) == ["user/Sources/User/User.swift:1:2: no", "bare: not judged, because it declares no target", "1 errors in 2 targets, 1 not judged, in some s"])
                #expect(ended.err.contains("rule codes errors: bare, low, user in "))
                #expect(ended.err.contains("rule codes errors: swift build --build-tests\n"))
                #expect(try scene.text("asked").split(separator: "\n").count == 2)
                #expect(try scene.text("composition/Package.swift").contains("PackageDescription"))
            }

            @Test(.hang) func `a build that a signal ends has its number after 128, and one that cannot start is an error`() async throws {
                let scene = try Scene()
                defer { scene.remove() }
                try await scene.program("swift", "echo \"$*\"; kill -9 $$")
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter()
                        #expect(try await Found.swift(["build", "a b"], in: ".", isStamped: false) == (137, "build a b\n"))
                    }
                }
                let error = await #expect(throws: Fleet.Error.self) { try await Found.swift(["build", "a", "b"], in: "\(scene.root)/none", isStamped: false) }
                #expect(error?.description.hasPrefix("cannot run swift build a: ") == true)
            }
        }
    #endif
#endif
