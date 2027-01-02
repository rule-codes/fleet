#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Readme
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Release.Next Tests` {
        typealias Next = Fleet.Application.Release.Next

        static func manifest(_ name: Swift.String, taking takes: [Swift.String] = [], traits: Swift.String = "") -> Swift.String {
            let taken = takes.map { ".package(url: \"https://github.com/\($0)\", branch: \"main\")" }.joined(separator: ", ")
            return
                "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"\(name)\", traits: [\(traits)], dependencies: [\(taken)], targets: [.target(name: \"\(name) kit\"), .target(name: \"Absent\")])\n"
        }

        static func record(_ symbols: Swift.String, head: Swift.String) -> Swift.String { "{\"head\": \"\(head)\", \"symbols\": [\(symbols)]}" }

        static func symbol(_ module: Swift.String, _ name: Swift.String, _ declaration: Swift.String, kind: Swift.String = "struct") -> Swift.String {
            "{\"module\": \"\(module)\", \"kind\": \"\(kind)\", \"name\": \"\(name)\", \"declaration\": \"\(declaration)\"}"
        }

        static let curl = """
            for last; do :; done
            case "$last" in
              */interface.json) file="$SERVED/interfaces/${last#https://rule.codes/packages/}"; if [ -e "$file" ]; then cat "$file"; printf '\\n200'; else printf '\\n404'; fi;;
              *) cat "$SERVED/$(basename "$last")";;
            esac
            """

        static func stage() async throws -> Fleet.Application.Stage {
            let stage = try Fleet.Application.Stage()
            try stage.tool("curl", Self.curl)
            for (name, takes, source) in [
                ("low", [], "public struct Low {}\n"), ("middle", ["rule-codes/Low"], "public import Low_All\npublic let part = Low()\n"),
                ("top", ["rule-codes/middle", "rule-codes/top"], "import middle_kit\npublic let top = 1\n"),
                ("far", ["rule-codes/middle"], "public import middle_kit\npublic let far = 1\n"),
            ] {
                try stage.write(Self.manifest(name, taking: takes), to: "site/rule-codes/\(name)/Package.swift")
                if name == "low" { try stage.write(Self.manifest(name).replacing("targets: [", with: "targets: [.target(name: \"Low All\"), "), to: "site/rule-codes/low/Package.swift") }
                if name == "top" { try stage.write(Self.manifest(name, taking: takes) + "// .enableUpcomingFeature(\"InternalImportsByDefault\")\n", to: "site/rule-codes/top/Package.swift") }
                try stage.write(source, to: "site/rule-codes/\(name)/Sources/\(name) kit/\(name).swift")
                let head = try await stage.repository("site/rule-codes/\(name)")
                if name == "low" { try stage.write(Self.record(Self.symbol("low_kit", "Low", "struct Low"), head: head), to: "interfaces/rule-codes/low/interface.json") }
                if name == "middle" {
                    try stage.write(Self.record(Self.symbol("middle_kit", "part", "let part: Low", kind: "property"), head: head), to: "interfaces/rule-codes/middle/interface.json")
                }
            }
            let names = ["Low", "middle", "top", "far"].map { "{\"repository\": \"rule-codes/\($0)\", \"takes\": []}" }
            try stage.write("{\"entries\": [\(names.joined(separator: ", "))]}", to: "packages.json")
            try stage.write("{\"ready\": []}", to: "ready.json")
            return stage
        }

        static func run(_ stage: Fleet.Application.Stage, _ options: [Swift.String], isLocal: Swift.Bool = true, exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
            let root = stage.root
            let files = isLocal ? ["--catalogue", "\(root)/packages.json", "--ready", "\(root)/ready.json", "--interfaces", "\(root)/interfaces"] : []
            return try await stage.run(["release", "next", "--into", "\(root)/release", "--site", "\(root)/site"] + files + options, exit: code, environment: ["SERVED": root])
        }

        @Test(.hang)
        func `a break runs up to what shows it, and what only names it gets the next last number`() async throws {
            let stage = try await Self.stage()
            let ended = try await Self.run(stage, ["--break", "Low"], exit: 1)
            #expect(
                ended.out == """
                    rule-codes/low\t0.1.0\t0.2.0\tit breaks
                    rule-codes/middle\t0.1.0\t0.2.0\trule-codes/low breaks, and its part shows Low
                    rule-codes/far\t0.1.0\tcannot be decided\trule-codes/middle breaks, and census has no interface record of rule-codes/far, which imports rule-codes/middle publicly
                    rule-codes/top\t0.1.0\t0.1.1\tit names rule-codes/middle, which breaks and which its public interface does not show
                    middle 2, last 1, undecided 1, unchanged 0

                    """
            )
            let changed = try await Self.run(stage, ["--change", "rule-codes/middle", "--version", "1.4.0"])
            #expect(changed.out == "rule-codes/middle\t1.4.0\t1.4.1\tit changed\nmiddle 0, last 1, undecided 0, unchanged 3\n")
            #expect(try await Self.run(stage, ["--break", "none"], exit: 2).err == "rule codes release next: there is no package rule-codes/none\n")
            #expect(try await Self.run(stage, ["--break", "low", "--version", "one"], exit: 2).err.contains("\"one\" is none"))
        }

        @Test(.hang)
        func `with a list only its packages move, each from its version there`() async throws {
            let stage = try await Self.stage()
            let commit = Swift.String(repeating: "a", count: 40)
            let rows = [("low", "0.3.0"), ("middle", "0.5.1"), ("other", "0.1.0")].map { "{\"name\": \"\($0)\", \"sha\": \"\(commit)\", \"role\": \"row\", \"version\": \"\($1)\"}" }
            try stage.write("[\(rows.joined(separator: ","))]", to: "list.json")
            let ended = try await Self.run(stage, ["--break", "low", "--list", "\(stage.root)/list.json"])
            #expect(ended.out.contains("rule-codes/low\t0.3.0\t0.4.0\tit breaks\nrule-codes/middle\t0.5.1\t0.6.0\t"))
            #expect(ended.out.hasSuffix("\nmiddle 2, last 0, undecided 0, unchanged 1\n"))
        }

        @Test(.hang)
        func `the records, the catalogue and the readiness are fetched where no copy is given`() async throws {
            let stage = try await Self.stage()
            let local = try await Self.run(stage, ["--break", "low"], exit: 1)
            let fetched = try await Self.run(stage, ["--break", "low"], isLocal: false, exit: 1)
            #expect(fetched.out == local.out)
            #expect(try stage.calls.count == 6)
            try stage.write("{\"entries\": [{\"repository\": \"low\"}]}", to: "packages.json")
            #expect(try await Self.run(stage, ["--break", "low"], isLocal: false, exit: 2).err == "rule codes release next: low is no repository\n")
            #expect(try await Self.run(stage, ["--break", "low"], exit: 2).err.contains("rule codes release next: "))
        }

        @Test(.hang)
        func `what changed since its tag gives each package its step`() async throws {
            let stage = try await Self.stage()
            let release = """
                set -e; cd "$1"; name=$2; before=$3; after=$4
                export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
                if [ -n "$before" ]; then printf '%s' "$before" > Package.swift; git commit -q -a -m before; fi
                git commit -q --allow-empty -m release; git tag 0.1.0; git reset -q --hard HEAD^
                if [ -n "$after" ]; then printf '%s' "$after" > Package.swift; echo 1 > README.md; git add -A; git commit -q -a -m after; fi
                echo "$(git rev-parse HEAD) $(git rev-parse 0.1.0)"
                """
            var rows: [Swift.String] = []
            for (name, traits, changes) in [
                ("same", ("", nil), "[]"), ("fixed", ("", ""), "[{\"kind\": \"struct\", \"name\": \"A\", \"isBreaking\": false}]"),
                ("broken", ("", ""), "[{\"kind\": \"struct\", \"name\": \"A\", \"isBreaking\": false}, {\"kind\": \"func\", \"name\": \"b\", \"isBreaking\": true}]"),
                ("trait", ("\"X\", \"Y\"", "\"Y\""), "[]"), ("unread", ("", ""), "null"),
            ] as [(Swift.String, (Swift.String, Swift.String?), Swift.String)] {
                try stage.write(Self.manifest(name), to: "site/rule-codes/\(name)/Package.swift")
                let takes = name == "fixed" ? ["rule-codes/same", "rule-codes/untagged"] : []
                _ = try await stage.repository("site/rule-codes/\(name)")
                let before = Self.manifest(name, taking: takes, traits: traits.0) + "// before\n"
                let after = traits.1.map { Self.manifest(name, taking: takes, traits: $0) } ?? ""
                let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", release, "sh", "\(stage.root)/site/rule-codes/\(name)", name, before, after])
                try #require(made.code == 0, "\(made.err)")
                let commits = made.out.split(whereSeparator: \.isWhitespace)
                rows.append("{\"repository\": \"rule-codes/\(name)\", \"head\": \"\(commits[0])\", \"tag\": {\"name\": \"0.1.0\", \"head\": \"\(commits[1])\"}, \"changes\": \(changes)}")
            }
            let commit = Swift.String(repeating: "a", count: 40)
            rows.append("{\"repository\": \"rule-codes/dated\", \"head\": \"\(commit)\", \"tag\": {\"name\": \"nightly\", \"head\": \"\(commit)\"}}")
            rows.append("{\"repository\": \"rule-codes/headless\", \"tag\": {\"name\": \"0.1.0\", \"head\": \"\(commit)\"}}")
            try stage.write(Self.manifest("untagged"), to: "site/rule-codes/untagged/Package.swift")
            _ = try await stage.repository("site/rule-codes/untagged")
            let names = ["same", "fixed", "broken", "trait", "untagged"].map { "{\"repository\": \"rule-codes/\($0)\"}" }
            try stage.write("{\"entries\": [\(names.joined(separator: ", "))]}", to: "packages.json")
            try stage.write("{\"ready\": [\(rows.joined(separator: ","))]}", to: "ready.json")
            let ended = try await Self.run(stage, [], exit: 1)
            #expect(
                ended.out == """
                    rule-codes/broken\t0.1.0\t0.2.0\tits func b changed since 0.1.0
                    rule-codes/trait\t0.1.0\t0.2.0\tit has no trait X any more
                    rule-codes/unread\t0.1.0\tcannot be decided\tcensus has not compared its head with 0.1.0
                    rule-codes/fixed\t0.1.0\t0.1.1\t2 files changed since 0.1.0, and none breaks
                    middle 2, last 1, undecided 1, unchanged 1

                    """
            )
        }

        @Test(.hang)
        func `what cannot be read stops the command with its reason`() async throws {
            let stage = try await Self.stage()
            func message() async throws -> Swift.String { try await Self.run(stage, ["--break", "low"], exit: 2).err }
            try stage.write("{}", to: "ready.json")
            #expect(try await message() == "rule codes release next: census's readiness holds no ready array\n")
            try stage.write("no", to: "ready.json")
            #expect(try await message().hasPrefix("rule codes release next: census's readiness is not JSON: "))
            try stage.write("{\"ready\": []}", to: "ready.json")
            try stage.write("no", to: "interfaces/rule-codes/low/interface.json")
            #expect(try await message().hasPrefix("rule codes release next: the interface record of rule-codes/low is not JSON: "))
            try stage.write("{}", to: "interfaces/rule-codes/low/interface.json")
            #expect(try await message() == "rule codes release next: the interface record of rule-codes/low holds no symbols\n")
            Fleet.Application.Sweep.remove("\(stage.root)/interfaces")
            Fleet.Application.Sweep.remove("\(stage.root)/site/rule-codes/top/.git/refs/heads/main")
            #expect(try await message() == "rule codes release next: rule-codes/top has no main, and census knows no head of it\n")
            let commit = Swift.String(repeating: "a", count: 40)
            try stage.write("{\"ready\": [{\"repository\": \"low\", \"head\": \"\(commit)\"}]}", to: "ready.json")
            try stage.write("{\"entries\": [{\"repository\": \"low\"}]}", to: "packages.json")
            #expect(try await message() == "rule codes release next: low is no repository\n")
        }

        @Test
        func `a trait that is gone or no longer on by default is a break, and a new one is none`() {
            func broken(_ before: Fleet::Fleet.Readme.Manifest, _ after: Fleet::Fleet.Readme.Manifest) -> Swift.String? { Next.broken(before, after) }
            #expect(broken(.init(traits: ["A", "B", "C"]), .init(traits: ["B"])) == "it has no trait A, C any more")
            #expect(broken(.init(traits: ["A", "B"], enabled: ["A", "B"]), .init(traits: ["A", "B"], enabled: ["A"])) == "its trait B is no longer on by default")
            #expect(broken(.init(traits: ["A"], enabled: ["A"]), .init(traits: ["A", "B"], enabled: ["A", "B"])) == nil)
        }

        @Test
        func `a product that is removed or renamed while its target stays is a break, and a new one is none`() {
            func manifest(_ products: Swift.String) -> Fleet::Fleet.Readme.Manifest {
                .init("let package = Package(name: \"kit\", products: [\(products)], targets: [.target(name: \"A\"), .executableTarget(name: \"t\")])")
            }
            let kit = manifest(".library(name: \"Kit\", targets: [\"A\"]), .executable(name: \"tool\", targets: [\"t\"])")
            let removed = manifest(".library(name: \"Kit\", targets: [\"A\"])")
            let renamed = manifest(".library(name: \"Kit Core\", targets: [\"A\"]), .executable(name: \"tool\", targets: [\"t\"])")
            #expect(Next.broken(kit, removed) == "it has no product tool any more")
            #expect(Next.broken(kit, renamed) == "it has no product Kit any more")
            #expect(Next.broken(removed, kit) == nil)
        }
    }
#endif
