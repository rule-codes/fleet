#if Command
    import Command
    import File_System
    import Git
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Testing
    import Version

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Outside {
        @Suite struct Test {
            static func run(_ command: [Swift.String], in directory: Swift.String) async throws -> Swift.String {
                try await `Fleet.Application.Sweep.Pinned Tests`.run(command, in: directory)
            }

            static func release(_ version: Swift.String, of name: Swift.String, in directory: Swift.String) async throws {
                let root = "\(directory)/\(name)"
                if version == "1.0.0" { _ = try await `Fleet.Application.Sweep.Form Tests`.package(name, taking: "", in: directory) }
                try Fleet.Application.Compose.write("public let version = \"\(version)\"\n", at: "\(root)/Sources/\(name)_module/version.swift")
                _ = try await `Fleet.Application.Sweep.Pinned Tests`.commit(in: root)
                _ = try await run(["git", "tag", version], in: root)
            }

            static func package(_ name: Swift.String, taking others: [Swift.String], in directory: Swift.String) async throws -> Swift.String {
                _ = try await `Fleet.Application.Sweep.Form Tests`.package(name, taking: "", in: directory)
                let manifest = "\(directory)/\(name)/Package.swift"
                let text = try Fleet::Fleet.Composition.text(at: File.Path(manifest))
                let taken = others.compactMap { $0.split(separator: "\"").dropFirst().first?.split(separator: "/").last }
                let products = taken.map { ".product(name: \"\($0)_module\", package: \"\($0)\")" }.joined(separator: ", ")
                let written = text.replacing("dependencies: [],\n", with: "dependencies: [\(others.joined(separator: ", "))],\n")
                    .replacing("dependencies: [])", with: "dependencies: [\(products)])")
                try Fleet.Application.Compose.write(written, at: manifest)
                try Fleet.Application.Compose.write("public let taken = \(others.count)\n", at: "\(directory)/\(name)/Sources/\(name)_module/taken.swift")
                return try await `Fleet.Application.Sweep.Pinned Tests`.commit(in: "\(directory)/\(name)")
            }

            @Test
            func `a requirement ends before the next version, and nowhere where no version follows`() {
                let version = Version.Semantic(major: 1, minor: 2, patch: 3)
                #expect(Fleet.Application.Sweep.Outside.end(of: .from(version)) == "exclusive(2.0.0)")
                #expect(Fleet.Application.Sweep.Outside.end(of: .upToNextMinor(from: version)) == "exclusive(1.3.0)")
                let last = Version.Semantic(major: 1, minor: .init(.max), patch: 0)
                #expect(Fleet.Application.Sweep.Outside.end(of: .upToNextMinor(from: last)) == "exclusive(2.0.0)")
                let greatest = Version.Semantic(major: .init(.max), minor: .init(.max), patch: 0)
                #expect(Fleet.Application.Sweep.Outside.end(of: .from(greatest)) == "unbounded")
                #expect(Fleet.Application.Sweep.Outside.end(of: .upToNextMinor(from: greatest)) == "unbounded")
            }

            @Test(.hang)
            func `a package from outside that gets a new version is found with both versions and its takers`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-outside-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-outside-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                let (elsewhere, origin) = ("\(work)/elsewhere", "\(work)/origin/rule-codes")
                try await Self.release("1.0.0", of: "log", in: elsewhere)
                let address = "\"file://\(elsewhere)/log\""
                let shas = [
                    ("app", try await Self.package("app", taking: [".package(url: \"https://github.com/rule-codes/core\", branch: \"main\")"], in: origin)),
                    ("core", try await Self.package("core", taking: [".package(url: \(address), from: \"1.0.0\")"], in: origin)),
                    ("kept", try await Self.package("kept", taking: [".package(url: \(address), \"1.0.0\"..<\"1.2.0\")"], in: origin)),
                    ("leaf", try await Self.package("leaf", taking: [], in: origin)),
                ]
                func list(of names: Swift.Set<Swift.String>) async throws -> Sweep::Sweep.List {
                    let shas = shas.filter { names.contains($0.0) }
                    let members = try await Fleet.Application.Tag.members(shas.map(\.0), at: shas.map { .init(sha: $0.1) }, tested: names, in: "\(work)/fleet", site: "\(work)/origin")
                    let rows = shas.map { #"{"name":"\#($0.0)","sha":"\#($0.1)","role":"row"}"# }
                    let packages = try await Fleet.Application.Tag.packages(of: members, in: "\(work)/first", cache: "\(work)/cache")
                    return try .init(try Sweep::Sweep.List(parsing: "[\(rows.joined(separator: ","))]").entries + packages)
                }
                func lines(_ list: Sweep::Sweep.List) async throws -> [Swift.String] {
                    try await Fleet.Application.Sweep.Outside.lines(of: list, in: "\(work)/outside", site: "\(work)/origin")
                }

                let same = try await list(of: ["app", "core", "leaf"])
                #expect(same.versions.keys.sorted() == ["elsewhere/log"])
                #expect(try await lines(same) == [])
                let every = try await list(of: ["app", "core", "kept", "leaf"])
                #expect(try await lines(every) == [])

                try await Self.release("1.1.0", of: "log", in: elsewhere)
                let moved = try await lines(same)
                #expect(moved.count == 1)
                #expect(moved.first?.hasPrefix("elsewhere/log: the list has 1.0.0 (") == true)
                #expect(moved.first?.contains("a new user gets 1.1.0 (") == true)
                #expect(moved.first?.hasSuffix("taken by 2 of the list's packages, themselves or beneath them") == true)

                let later = try await list(of: ["app", "core", "kept", "leaf"])
                try await Self.release("1.2.0", of: "log", in: elsewhere)
                let alone = try await lines(later)
                #expect(alone.count == 1)
                #expect(alone.first?.hasPrefix("core alone: elsewhere/log: the list has 1.1.0 (") == true)
                #expect(alone.first?.contains("a new user gets 1.2.0 (") == true)
            }

            @Test
            func `a requirement that names its versions ends where it says, and one that names a commit ends there`() throws {
                let (low, high) = (Version.Semantic(major: 1, minor: 0, patch: 0), Version.Semantic(major: 1, minor: 2, patch: 0))
                #expect(Fleet.Application.Sweep.Outside.end(of: .upToNextMajor(from: low)) == "exclusive(2.0.0)")
                #expect(Fleet.Application.Sweep.Outside.end(of: .exact(low)) == "inclusive(1.0.0)")
                #expect(Fleet.Application.Sweep.Outside.end(of: low..<high).contains("1.2.0"))
                #expect(Fleet.Application.Sweep.Outside.end(of: .branch("main")) == "main")
            }

            @Test
            func `an address is known by its last two names, without a slash, .git or capitals`() {
                for address in ["https://github.com/Apple/Swift-Log", "https://github.com/apple/swift-log.git", "https://github.com/apple/swift-log.git/", "/a/apple/swift-log/"] {
                    #expect(Fleet.Application.Sweep.Outside.slug(of: address) == "apple/swift-log")
                }
            }

            #if !os(Windows)
                static func members(_ packages: [(name: Swift.String, dependencies: [Swift.String])], in stage: Fleet.Application.Stage) throws -> [Fleet.Composition.Member] {
                    try packages.map { name, dependencies in
                        try stage.write(
                            "// swift-tools-version: 6.4\nimport PackageDescription\nlet package = Package(name: \"\(name)\", dependencies: [\(dependencies.joined(separator: ", "))])\n",
                            to: "\(name)/Package.swift"
                        )
                        return try Fleet.Composition.Member(checkout: File.Directory(File.Path("\(stage.root)/\(name)")))
                    }
                }

                @Test(.hang)
                func `of the packages that end one from outside at the same version the one with the least beneath it is resolved alone`() throws {
                    func fleet(_ name: Swift.String) -> Swift.String { ".package(url: \"https://github.com/rule-codes/\(name)\", branch: \"main\")" }
                    let (low, high) = (#".package(url: "https://github.com/apple/swift-log.git", from: "1.0.0")"#, #".package(url: "https://github.com/Apple/swift-log", "1.0.0"..<"1.5.0")"#)
                    let commit = Swift.String(repeating: "a", count: 40)
                    let members = try Self.members(
                        [
                            ("app", [low, fleet("core")]), ("core", [low, fleet("leaf")]), ("side", [low, fleet("leaf")]), ("kept", [high]), ("leaf", []),
                            (
                                "fixed",
                                [
                                    ".package(url: \"https://github.com/apple/swift-nio\", revision: \"\(commit)\")", ".package(path: \"/a/apple/near\")",
                                    ".package(url: \"/a/acme/file\", branch: \"b\")",
                                ]
                            ),
                        ],
                        in: Fleet.Application.Stage()
                    )
                    #expect(Fleet.Application.Sweep.Outside.apart(members).map { "\($0.name)" } == ["core", "kept"])
                    let fixed = try #require(members.last)
                    #expect(Fleet.Application.Sweep.Outside.ends(of: fixed) == ["apple/swift-nio": commit, "acme/file": "b"])
                    let app = try #require(members.first)
                    #expect(Fleet.Application.Sweep.Outside.beneath(app, among: members).map { "\($0.name)" } == ["app", "core", "leaf"])
                    #expect(Fleet.Application.Sweep.Outside.takers(of: "apple/swift-log", among: members) == ["app", "core", "side", "kept"])
                }

                @Test(.hang)
                func `a list whose versions still hold gives the status 0, one that moved 1, and one that cannot be read 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let sha = try await `Fleet.Application.Sweep.Form Tests`.package("leaf", taking: "", in: "\(stage.root)/origin/rule-codes")
                    let row = #"{"name": "leaf", "sha": "\#(sha)", "role": "row"}"#
                    try stage.write("[\(row)]", to: "list.json")
                    try stage.write("", to: "work/outside/stale")
                    let same = try await stage.run("sweep", "outside", "list.json", environment: stage.redirected)
                    #expect(same.out == "each of the 0 packages from outside still resolves to the list's version\n")
                    #expect(try stage.exists("work/outside/fleet/leaf/Package.swift"))
                    #expect(try !stage.exists("work/outside/stale"))
                    try stage.write(#"[\#(row), {"name": "apple/swift-log", "sha": "\#(sha)", "role": "package", "version": "1.2.3"}]"#, to: "list.json")
                    let moved = try await stage.run("sweep", "outside", "list.json", "--into", "again", exit: 1, environment: stage.redirected)
                    #expect(moved.out.hasPrefix("apple/swift-log: the list has 1.2.3 ("))
                    #expect(
                        moved.out.hasSuffix("), a new user gets none; taken by 0 of the list's packages, themselves or beneath them\n1 packages from outside no longer resolve to the list's version\n")
                    )
                    #expect(try await stage.run("sweep", "outside", "none.json", exit: 2).err.hasPrefix("rule codes sweep outside: "))
                }
            #endif
        }
    }
#endif
