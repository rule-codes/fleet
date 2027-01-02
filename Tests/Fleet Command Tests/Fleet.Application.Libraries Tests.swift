#if Command
    import Fleet_Command_Test_Support
    import File_System
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Libraries Tests` {
        @Test func `the manifests of a directory are Package.swift and its version-specific ones`() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-libraries-tests", key: "", suffix: "")
            let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-libraries-"))"
            defer { Fleet.Application.Sweep.remove(root) }
            try Fleet.Application.Compose.make(root)
            for name in ["Package.swift", "Package@swift-6.0.swift", "Package.resolved", "Other.swift"] {
                try Fleet.Application.Compose.write("", at: "\(root)/\(name)")
            }
            #expect(try Fleet.Application.Libraries.manifests(in: root) == ["\(root)/Package.swift", "\(root)/Package@swift-6.0.swift"])
            #expect(try Fleet.Application.Libraries.manifests(in: "\(root)/absent").isEmpty)
        }

        @Test func `a linked library maps to its apt package, one that libc holds to none, and an unknown one is named`() {
            let manifest = """
                .systemLibrary(name: "A")
                .linkTarget(linkerSettings: [.linkedLibrary("uuid", .when(platforms: [.linux])), .linkedLibrary("m"), .linkedLibrary("foo")])
                """
            let need = Fleet.Application.Libraries.need(manifests: [manifest])
            #expect(need == .init(packages: ["uuid-dev"], unmapped: ["foo"], unknown: []))
        }

        @Test func `a manifest that names Valgrind as its provider installs it`() {
            let manifest = #".systemLibrary(name: "V", providers: [.apt(["valgrind"])])"#
            #expect(Fleet.Application.Libraries.need(manifests: [manifest]) == .init(packages: ["valgrind"]))
        }

        @Test func `each library of the map has its package, those of libc have none, and a list that does not end is not read`() {
            let packages = [
                "uuid": "uuid-dev", "uring": "liburing-dev", "z": "zlib1g-dev", "ssl": "libssl-dev", "crypto": "libssl-dev", "curl": "libcurl4-openssl-dev",
                "sqlite3": "libsqlite3-dev", "xml2": "libxml2-dev",
            ]
            for (library, package) in packages { #expect(Fleet.Application.Libraries.package(of: library) == package) }
            #expect(Fleet.Application.Libraries.known == Swift.Set(packages.values).union(["valgrind"]))
            for library in ["c", "dl", "m", "pthread", "rt", "util", "resolv"] { #expect(Fleet.Application.Libraries.package(of: library)?.isEmpty == true) }
            #expect(Fleet.Application.Libraries.package(of: "odd") == nil)
            #expect(Fleet.Application.Libraries.need(manifests: [#".linkedLibrary("z"), .linkedLibrary("uuid"#]) == .init(packages: ["zlib1g-dev"]))
        }

        @Test func `an apt provider is kept only when the map knows it`() {
            let manifest = #".systemLibrary(name: "S", providers: [.apt(["libsqlite3-dev", "evil-package"])])"#
            let other = #".linkedLibrary("z")"#
            let need = Fleet.Application.Libraries.need(manifests: [manifest, other])
            #expect(need == .init(packages: ["libsqlite3-dev", "zlib1g-dev"], unmapped: [], unknown: ["evil-package"]))
        }
    }

    #if !os(Windows)
        @Suite(.hang) struct `Fleet.Application.Libraries.run Tests` {
            static let manifest = """
                .linkedLibrary("uuid"), .linkedLibrary("sqlite3"), .linkedLibrary("m"), .linkedLibrary("odd"),
                .apt(["libssl-dev", "strange-dev"])
                """

            static func stage() throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(manifest, to: "Package.swift")
                try stage.tool("apt-get", "")
                try stage.tool("sleep", "")
                try stage.tool("dpkg", "[ $2 = uuid-dev ]")
                try stage.tool("swift", "")
                return stage
            }

            @Test
            func `each package that is missing is installed, and a name the map does not know is a warning`() async throws {
                let stage = try Self.stage()
                let ended = try await stage.run("libraries", "Package.swift", environment: ["GITHUB_STEP_SUMMARY": "\(stage.root)/summary.md"])
                #expect(ended.out == "libsqlite3-dev libssl-dev uuid-dev\n")
                #expect(ended.err.contains("::warning::No apt mapping for linked library 'odd'."))
                #expect(ended.err.contains("::warning::Apt provider 'strange-dev' is not in"))
                #expect(ended.err.contains("Installing system dev-packages: libsqlite3-dev libssl-dev\n"))
                #expect(
                    try stage.calls == [
                        "dpkg -s libsqlite3-dev", "dpkg -s libssl-dev", "dpkg -s uuid-dev", "apt-get update -qq",
                        "apt-get install -qq -y libsqlite3-dev libssl-dev",
                    ]
                )
                #expect(try !stage.exists("summary.md"))
            }

            @Test
            func `nothing is installed where every package is there or none is needed`() async throws {
                let stage = try Self.stage()
                try stage.tool("dpkg", "")
                #expect(try await stage.run("libraries", "Package.swift").err.contains("Installing") == false)
                #expect(try stage.calls.allSatisfy { $0.hasPrefix("dpkg ") })
                try stage.write("", to: "Package.swift")
                #expect(try await stage.run("libraries", environment: ["GITHUB_STEP_SUMMARY": "\(stage.root)/summary.md"]).out == "\n")
                #expect(try !stage.exists("summary.md"))
            }

            @Test
            func `the graph is the package, its tests and every checkout beneath them, and the summary names what it needs`() async throws {
                let stage = try Self.stage()
                try stage.write(#".linkedLibrary("uuid")"#, to: "Package.swift")
                try stage.write(#".linkedLibrary("z")"#, to: ".build/checkouts/a/Package.swift")
                try stage.write(#".linkedLibrary("curl")"#, to: ".build/checkouts/b/Package@swift-6.0.swift")
                try stage.write(#".linkedLibrary("xml2")"#, to: "Tests/Package.swift")
                try stage.tool("swift", "[ $3 = . ]")
                try stage.tool("dpkg", "")
                try stage.write("before\n", to: "summary.md")
                let summary = ["GITHUB_STEP_SUMMARY": "\(stage.root)/summary.md"]
                let ended = try await stage.run("libraries", environment: summary)
                #expect(ended.out == "libcurl4-openssl-dev libxml2-dev uuid-dev zlib1g-dev\n")
                #expect(ended.err.contains("::warning::swift package resolve failed for Tests; the system libraries are read from what resolved\n"))
                #expect(!ended.err.contains("resolve failed for .;"))
                #expect(
                    try stage.calls.prefix(2) == [
                        "swift package --package-path . resolve --enable-all-traits", "swift package --package-path Tests resolve --enable-all-traits",
                    ]
                )
                let line = "System dev-packages provisioned for this graph: `libcurl4-openssl-dev libxml2-dev uuid-dev zlib1g-dev`\n"
                #expect(try stage.text("summary.md") == "before\n" + line)
                _ = try await stage.run("libraries", environment: ["GITHUB_STEP_SUMMARY": "\(stage.root)/new.md"])
                #expect(try stage.text("new.md") == line)
                _ = try await stage.run("libraries", environment: ["GITHUB_STEP_SUMMARY": ""])
            }

            @Test
            func `a list of packages that cannot be read is asked for three times, with a pause between`() async throws {
                let stage = try Self.stage()
                try stage.tool("apt-get", "[ $1 != update ]")
                let ended = try await stage.run("libraries", "Package.swift", exit: 1)
                #expect(ended.err.contains("rule codes libraries: "))
                #expect(ended.err.contains("apt-get update failed three times"))
                let asked = try stage.calls.filter { !$0.hasPrefix("dpkg") }
                #expect(asked == ["apt-get update -qq", "sleep 20", "apt-get update -qq", "sleep 20", "apt-get update -qq"])

                let second = try Self.stage()
                try second.tool("apt-get", "[ $1 != update ] || [ -e tried ] || { touch tried; exit 1; }")
                _ = try await second.run("libraries", "Package.swift")
                let repaired = try second.calls.filter { !$0.hasPrefix("dpkg") }
                #expect(repaired == ["apt-get update -qq", "sleep 20", "apt-get update -qq", "apt-get install -qq -y libsqlite3-dev libssl-dev"])
            }

            @Test
            func `a package that cannot be installed ends with the status 1`() async throws {
                let stage = try Self.stage()
                try stage.tool("apt-get", "[ $1 != install ]")
                #expect(try await stage.run("libraries", "Package.swift", exit: 1).err.contains("apt-get install failed for libsqlite3-dev libssl-dev"))
                try stage.tool("dpkg", "kill -9 $$")
                #expect(try await stage.run("libraries", "Package.swift", exit: 1).err.contains("apt-get install failed for libsqlite3-dev libssl-dev uuid-dev"))
            }

            @Test
            func `a runner without apt-get is left alone`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("sh", "exec /bin/sh \"$@\"")
                let ended = try await stage.run("libraries", environment: ["PATH": "\(stage.root)/bin"])
                #expect(ended.err == "no apt-get (non-Debian runner): skipping system-dependency derivation\n")
                #expect(ended.out.isEmpty)
            }

            @Test
            func `a program that cannot be started is named by its first two words`() async throws {
                let long = Swift.String(repeating: "x", count: 4_000_000)
                await #expect {
                    try await Fleet.Application.Libraries.run(["dpkg", "-s", long])
                } throws: {
                    "\($0)".contains("cannot run dpkg -s: ")
                }
            }
        }
    #endif

    @Suite(.instance) struct `Fleet.Application.Sweep.Heads Tests` {
        typealias Heads = Fleet.Application.Sweep.Heads

        @Test func `a repository with no head is left out, and a profile repository only of rule-codes`() throws {
            let lines = try Heads.parse(
                """
                {"name":"b","sha":"2"}
                {"name":".github","sha":"3"}
                {"name":"empty","sha":""}
                {"name":"a","sha":"1"}
                """
            )
            #expect(
                Heads.entries(lines: lines, organization: "rule-works") == [
                    .init(name: "b", owner: "rule-works", sha: "2"), .init(name: "a", owner: "rule-works", sha: "1"),
                ]
            )
            #expect(Heads.entries(lines: lines, organization: "rule-codes").count == 3)
        }

        @Test func `the file is sorted by name and a read short of the count is incomplete`() {
            let text = Heads.text([.init(name: "b", owner: "o", sha: "2"), .init(name: "a", owner: "o", sha: "1")])
            #expect(text == "[{\"name\":\"a\",\"owner\":\"o\",\"sha\":\"1\"},{\"name\":\"b\",\"owner\":\"o\",\"sha\":\"2\"}]\n")
            let described = Heads.text([.init(name: "a", owner: "o", sha: "1", description: "say \"hi\"\n")])
            #expect(described == "[{\"name\":\"a\",\"owner\":\"o\",\"sha\":\"1\",\"description\":\"say \\\"hi\\\"\\n\"}]\n")
            #expect(Heads.complete(read: 95, total: 100))
            #expect(!Heads.complete(read: 94, total: 100))
        }

        @Test func `a sweep that asks for the forks reads rule-forks once`() {
            #expect(Heads.organizations(["rule-codes"], forks: true) == ["rule-codes", "rule-forks"])
            #expect(Heads.organizations(["rule-codes", "rule-forks"], forks: true) == ["rule-codes", "rule-forks"])
            #expect(Heads.organizations(["rule-codes"], forks: false) == ["rule-codes"])
        }

        @Test func `the organizations read are those a census names, and the three when it names none`() throws {
            let named = try JSON.parse(#"{"reader":16,"owners":["rule-codes","rule-forks"],"heads":{}}"#)
            #expect(Heads.organizations(held: named) == ["rule-codes", "rule-forks"])
            #expect(Heads.organizations(held: try JSON.parse(#"{"reader":16,"heads":{}}"#)) == Heads.organizations)
            #expect(Heads.organizations(held: try JSON.parse(#"{"reader":16,"owners":[],"heads":{}}"#)) == Heads.organizations)
        }

        @Test func `a pin names the pushed head, or the commit given in its place`() throws {
            let pushed: [Heads.Entry] = [.init(name: "census", owner: "o", sha: "1"), .init(name: "rule", owner: "o", sha: "2")]
            let pinned = try Heads.pinned(["census", "rule=", "rule=9"], entries: pushed)
            #expect(pinned.map(\.name) == ["census", "rule", "rule"])
            #expect(pinned.map(\.sha) == ["1", "2", "9"])
            #expect(throws: (any Swift.Error).self) { try Heads.pinned(["absent"], entries: pushed) }
        }

        @Test func `a head asked for takes the place of the pushed one`() {
            let pushed: [Heads.Entry] = [.init(name: "a", owner: "o", sha: "1", description: "A"), .init(name: "b", owner: "o", sha: "2")]
            #expect(
                Heads.entries(pushed, at: "a@9 c@8") == [
                    .init(name: "a", owner: "o", sha: "9", description: "A"), .init(name: "b", owner: "o", sha: "2"),
                ]
            )
            #expect(Heads.entries(pushed, at: "") == pushed)
        }

        @Test func `a sweep of repositories it does not find ends, and names the right spelling`() throws {
            let names = ["OpenCombine-OpenCombine", "time"]
            #expect {
                try Heads.check(["time", "opencombine-opencombine"], among: names)
            } throws: { "\($0)".contains("opencombine-opencombine (it is OpenCombine-OpenCombine)") }
            #expect {
                try Heads.check(["absent"], among: names)
            } throws: { "\($0)".contains("--only names no public repository: absent") }
            try Heads.check(["OpenCombine-OpenCombine", "absent"], among: names)
            try Heads.check([], among: names)
        }
    }
#endif
