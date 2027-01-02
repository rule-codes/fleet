#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Source
    import Source_Swift
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Counted
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Tag+run Tests` {
        typealias Stage = Fleet.Application.Stage

        static let swift = """
            \(Stage.dump)
            case "$*" in
                *dump-package*) dump "$@" ;;
                *"package resolve"*) if [ -e "$TMPDIR/answers/resolve" ]; then . "$TMPDIR/answers/resolve"; fi ;;
                *) if [ -e "$TMPDIR/answers/build" ]; then . "$TMPDIR/answers/build"; fi ;;
            esac
            """

        static func manifest(_ name: Swift.String, taking others: [Swift.String], more: Swift.String = "") -> Swift.String {
            let taken = others.map { ".package(url: \"\($0)\", branch: \"main\")" }.joined(separator: ", ")
            return "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"\(name)\", \(more)dependencies: [\(taken)], targets: [.target(name: \"\(name)\")])\n"
        }

        static func add(_ name: Swift.String, taking others: [Swift.String] = [], tags: [Swift.String] = [], more: Swift.String = "", to stage: Stage) async throws -> Swift.String {
            let folder = "origin/rule-codes/\(name)"
            try stage.write(Self.manifest(name, taking: others.map { $0.contains(":") ? $0 : "https://github.com/rule-codes/\($0)" }, more: more), to: "\(folder)/Package.swift")
            try stage.write("public enum A {}\n", to: "\(folder)/Sources/\(name)/A.swift")
            try stage.write("# \(name)\n", to: "\(folder)/README.md")
            return try await stage.repository("\(folder)", tags: tags)
        }

        static func stage() async throws -> (stage: Stage, heads: [Swift.String: Swift.String]) {
            let stage = try Stage()
            try stage.tool("swift", Self.swift)
            var heads: [Swift.String: Swift.String] = [:]
            for name in Fleet::Fleet.Counted.Scratch.measuring { heads[name] = try await Self.add(name, to: stage) }
            heads["low"] = try await Self.add("low", tags: ["0.1.0"], to: stage)
            heads["top"] = try await Self.add("top", taking: ["low"], to: stage)
            return (stage, heads)
        }

        static func run(_ stage: Stage, _ arguments: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Stage.Ended {
            try await stage.run(["tag", "--into", "\(stage.root)/tag"] + arguments, exit: code, environment: stage.redirected)
        }

        static func ready(_ heads: [Swift.String: Swift.String], missing: Swift.String = "", in stage: Stage) throws -> Swift.String {
            let rows = heads.sorted { $0.key < $1.key }.map { #"{"repository": "rule-codes/\#($0.key)", "head": "\#($0.value)", "ready": true, "missing": [\#(missing)]}"# }
            try stage.write("{\"ready\": [\(rows.joined(separator: ", "))]}", to: "ready.json")
            return "\(stage.root)/ready.json"
        }

        @Test
        func `closed pins the set and all it takes, writes the manifests of the release and stops`() async throws {
            let (stage, heads) = try await Self.stage()
            let (low, top) = (try #require(heads["low"]), try #require(heads["top"]))
            let out = try await Self.run(stage, "--closed", "top@0.1.0").out
            #expect(out.contains("\nsnapshot: 4 commits, 1 of the set, in \(stage.root)/tag/snapshot.json\n"), "\(out)")
            #expect(out.contains(", with 0 packages from outside\n"))
            #expect(out.contains("\nlow \(low) has the tag 0.1.0\n"))
            #expect(out.contains("\ntop \(top) closed, may be tagged 0.1.0\n"))
            #expect(out.hasSuffix("\n1 of 1 rows are closed; 1 may be tagged; 1 more have the tag already; 2 more were never released and are not in the set\n"))
            #expect(try stage.text("tag/manifests/top/Package.swift").contains("low\", .upToNextMinor(from: \"0.1.0\")"))
            #expect(try stage.text("tag/manifests/top/README.md") == "# top\n")
            #expect(try !stage.exists("tag/manifests/low") && !stage.exists("tag/composition"))
            #expect(try stage.text("tag/snapshot.json").contains("\"\(top)\""))
        }

        @Test
        func `a set is built and tested together once, and a row that is ready may be tagged`() async throws {
            let (stage, heads) = try await Self.stage()
            let ready = try await Self.run(stage, "--ready", try Self.ready(heads, in: stage), "top@0.1.0")
            #expect(ready.out.contains(" closed, may be tagged 0.1.0\n"), "\(ready)")
            #expect(ready.out.hasSuffix("\nno tag was made\n"))
            #expect(try stage.text("tag/composition/results.jsonl").contains(#""name":"top""#))
            let missing = try await Self.run(stage, "--ready", try Self.ready(heads, missing: "\"lint: red\"", in: stage), "top@0.1.0", exit: 1)
            #expect(missing.out.contains(" closed, may not be tagged 0.1.0: census: lint: red\n"), "\(missing)")
        }

        @Test
        func `sweep takes the commit the latest sweep built of a package and of all it takes`() async throws {
            let (stage, heads) = try await Self.stage()
            func checks(_ state: Swift.String) throws -> Swift.String {
                let rows = ["low", "top"].flatMap { name in
                    [("linux", "green"), ("allocations", state)].map { kind, state in
                        #"{"repository": "rule-codes/\#(name)", "head": "\#(heads[name] ?? "")", "kind": "\#(kind)", "state": "\#(state)", "detail": "d"}"#
                    }
                }
                try stage.write("{\"checks\": [\(rows.joined(separator: ", "))]}", to: "checks.json")
                return "\(stage.root)/checks.json"
            }
            let green = try await Self.run(stage, "--sweep", "--checks", try checks("green"), "top@0.1.0").out
            #expect(green.contains("snapshot: 2 commits, 1 of the set"), "\(green)")
            #expect(green.contains(" closed, may be tagged 0.1.0\n"))
            #expect(green.hasSuffix("\ndry run: no tag was made\n"))
            let red = try await Self.run(stage, "--sweep", "--checks", try checks("red"), "top@0.1.0", exit: 1).out
            #expect(red.contains(" closed, may not be tagged 0.1.0: allocations: red: d\n"), "\(red)")
            #expect(try await Self.run(stage, "--sweep", "top@0.1.0", "low@0.1.0", exit: 2).err.contains("--sweep takes one repository"))
            #expect(try await Self.run(stage, "--sweep", "--closed", "top@0.1.0", exit: 2).err.contains("--sweep builds nothing"))
        }

        @Test
        func `a breaking version is held by what takes it, and what takes it elsewhere is noted`() async throws {
            let (stage, _) = try await Self.stage()
            try stage.write(#"{"entries": [{"repository": "rule-codes/low", "taken": ["rule-codes/top", "rule-forks/x"]}]}"#, to: "catalogue.json")
            let out = try await Self.run(stage, "--closed", "--catalogue", "\(stage.root)/catalogue.json", "low@0.2.0").out
            #expect(out.contains("\nlow: 0.2.0 breaks 0.1.0; outside rule-codes, these take it: rule-forks/x\n"), "\(out)")
            #expect(out.contains(" closed, may not be tagged 0.2.0: 0.2.0 breaks 0.1.0, and these take it and are not in the release: top\n"))
        }

        @Test
        func `what keeps a manifest or a README from the release is the reason of its row`() async throws {
            let (stage, _) = try await Self.stage()
            _ = try await Self.add("branch", taking: ["https://github.com/apple/x"], to: stage)
            _ = try await Self.add("made", more: "products: [.library(name: \"made\", targets: [\"made\"])], ", to: stage)
            let out = try await Self.run(stage, "--closed", "--version", "0.1.0", "branch", "made").out
            #expect(out.contains("its manifest names https://github.com/apple/x by branch: \"main\", not by a version"), "\(out)")
            #expect(out.contains("the README of rule-codes/made has no section"), "\(out)")
        }

        @Test
        func `what cannot be read or resolved ends the command`() async throws {
            let (stage, _) = try await Self.stage()
            let absent = try await Self.run(stage, "--closed", "gone@0.1.0", exit: 2).err
            #expect(absent.hasPrefix("rule codes tag: ") && absent.contains("cannot read the tags and the head of main of https://github.com/rule-codes/gone: "), "\(absent)")
            try stage.write("echo 'error: no versions' >&2; exit 1\n", to: "answers/resolve")
            let unresolved = try await Self.run(stage, "--closed", "top@0.1.0", exit: 2).err
            #expect(unresolved.contains("the packages do not resolve together: error: no versions"), "\(unresolved)")
        }

        @Test
        func `a row that takes a package never released is open, and closed exits with 1`() async throws {
            let (stage, _) = try await Self.stage()
            _ = try await Self.add("bare", to: stage)
            _ = try await Self.add("user", taking: ["bare"], to: stage)
            let out = try await Self.run(stage, "--closed", "user@0.1.0", exit: 1).out
            #expect(out.contains(" open, may not be tagged 0.1.0: it takes bare, not released and not closed"), "\(out)")
        }

        @Test
        func `the packages from outside are those the resolution pins`() async throws {
            let (stage, _) = try await Self.stage()
            let pin = #"{"location":"https://github.com/apple/swift-log","state":{"revision":"\#(Swift.String(repeating: "a", count: 40))","version":"1.2.3"}}"#
            try stage.write("echo '{\"pins\":[\(pin)]}' > \"$4/Package.resolved\"\n", to: "answers/resolve")
            #expect(try await Self.run(stage, "--closed", "top@0.1.0").out.contains(", with 1 packages from outside\n"))
            #expect(try stage.text("tag/snapshot.json").contains("apple/swift-log"))
            let folder = "\(stage.root)/cached"
            guard case .success(let none) = try await Fleet.Application.Tag.resolution(of: [], in: folder, cache: "\(stage.root)/cache") else {
                Issue.record("a composition of nothing resolves")
                return
            }
            #expect(none.isEmpty)
        }

        static func member(_ manifest: Swift.String, in stage: Stage) async throws -> Fleet.Composition.Member {
            try stage.write(manifest, to: "fleet/kit/Package.swift")
            try stage.write("# kit\n", to: "fleet/kit/README.md")
            _ = try await stage.repository("fleet/kit")
            return try .init(checkout: File.Directory(Fleet.Application.Compose.path("\(stage.root)/fleet/kit")))
        }

        @Test
        func `a manifest that no version can stand in, or that SwiftPM cannot read, is a reason, and one that is gone an error`() async throws {
            let stage = try Stage()
            func checked(_ member: Fleet.Composition.Member, in fleet: Swift.String = "fleet") async throws -> [Swift.String] {
                let form = Fleet.Application.Tag.Release.form(of: [.init(name: "kit", sha: "", version: .init(major: 0, minor: 1, patch: 0))])
                return try await Fleet.Application.Tag.Release.check([member], as: form, known: [:], in: "\(stage.root)/\(fleet)", into: "\(stage.root)/made")["kit"] ?? []
            }
            let unnamed = try await Self.member(Self.manifest("kit", taking: ["https://github.com/rule-codes/gone"]), in: stage)
            let missing = try await checked(unnamed)
            #expect(missing.count == 1 && missing.first?.hasPrefix("its manifest cannot name a version: ") == true, "\(missing)")
            try stage.write("let package = \n", to: "fleet/kit/Package.swift")
            let torn = try await checked(unnamed)
            #expect(torn.last?.hasPrefix("SwiftPM cannot read its manifest with the versions: ") == true, "\(torn)")
            await #expect(throws: Fleet.Error.self) { try await checked(unnamed, in: "gone") }
            #expect { try Fleet.Application.Tag.Release.readme(of: "other", as: Fleet.Application.Tag.Release.form(of: []), in: "\(stage.root)/fleet/kit") } throws: {
                "\($0)".contains("other has no version: ")
            }
        }

        @Test
        func `a package with no README gets the one of its tag generated, and it is committed in the release form`() async throws {
            let stage = try Stage()
            try stage.write(Self.manifest("kit", taking: []), to: "fleet/kit/Package.swift")
            try stage.write("public enum A {}\n", to: "fleet/kit/Sources/kit/A.swift")
            _ = try await stage.repository("fleet/kit")
            let member = try Fleet.Composition.Member(checkout: File.Directory(Fleet.Application.Compose.path("\(stage.root)/fleet/kit")))
            let form = Fleet.Application.Tag.Release.form(of: [.init(name: "kit", sha: "", version: .init(major: 0, minor: 1, patch: 0))])
            let found = try await Fleet.Application.Tag.Release.check([member], as: form, known: [:], in: "\(stage.root)/fleet", into: "\(stage.root)/made") {
                repository,
                version,
                _ async throws(Fleet.Error) in
                "# \(repository) \(version)\n"
            }
            #expect(found["kit"] == [])
            #expect(try stage.text("made/kit/README.md") == "# rule-codes/kit 0.1.0\n")
            let release = try await Fleet.Application.Release.Derived.commit("\(stage.root)/fleet/kit", manifests: "\(stage.root)/made/kit", as: form)
            let shown = try await Fleet.Application.Release.Derived.git(["-C", "\(stage.root)/fleet/kit", "show", "\(release):README.md"])
            #expect(shown == "# rule-codes/kit 0.1.0")
        }

        @Test
        func `a member that cannot be fetched or read is named`() async throws {
            let stage = try Stage()
            let fleet = "\(stage.root)/fleet"
            await #expect { try await Fleet.Application.Tag.members(["kit"], at: [.init(sha: "main")], tested: [], in: fleet) } throws: { "\($0)".contains("kit: main is not the commit of kit") }
            try stage.write("let package = \n", to: "fleet/kit/Package.swift")
            let sha = try await stage.repository("fleet/kit")
            await #expect(throws: Fleet.Error.self) { try await Fleet.Application.Tag.members(["kit"], at: [.init(sha: sha)], tested: [], in: fleet) }
        }
    }
#endif
