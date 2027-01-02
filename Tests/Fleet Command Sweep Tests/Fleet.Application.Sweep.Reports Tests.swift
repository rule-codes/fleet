#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import Environment
    import File_System
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Readme
    import Fleet_Sweep
    import Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Sweep.Reports Tests` {
        static let checks = ["interface", "readme", "coverage", "laws", "conformances"]

        @Test(.hang)
        func `the line of a check holds a key, which the same inputs give twice and a change in the package or beneath it changes`() async throws {
            let work = try Work()
            defer { work.remove() }
            func measurements(changing changed: Swift.String = "") async throws -> [Swift.String: Sweep::Sweep.Measurement] {
                try await work.lines(changing: changed).compactMapValues { try Sweep::Sweep.Check(json: $0).measurement }
            }
            let (first, again) = (try await measurements(), try await measurements())
            let (own, below) = (try await measurements(changing: "app"), try await measurements(changing: "leaf"))
            for check in Self.checks {
                let first = try #require(first[check], "\(check)")
                #expect(!first.key.isEmpty, "\(check)")
                #expect(first.check.contains("\(check):"))
                #expect(first.machine == "machine", "\(check)")
                #expect(first.compiler.contains("Swift version"), "\(check)")
                #expect(again[check] == first, "\(check)")

                let changed = try #require(own[check], "\(check)")
                #expect(changed.key != first.key, "\(check)")
                #expect(changed.content != first.content, "\(check)")
                #expect(changed.beneath == first.beneath, "\(check)")

                let beneath = try #require(below[check], "\(check)")
                #expect(beneath.key != first.key, "\(check)")
                #expect(beneath.content == first.content, "\(check)")
                #expect(beneath.beneath != first.beneath, "\(check)")
            }
        }

        @Test(.hang)
        func `each check has a key of its own, and a repository reached after the deadline has one for each`() async throws {
            let work = try Work()
            defer { work.remove() }
            let measured = try await work.lines()
            #expect(Self.checks.allSatisfy { Swift.String(measured[$0]?["state"] ?? .null) == "green" }, "\(measured)")
            #expect(Swift.Set(Self.checks.map { Self.key(measured[$0]) }).count == Self.checks.count)
            let late = try await work.lines(deadline: 0)
            for check in Self.checks {
                #expect(Swift.String(late[check]?["state"] ?? .null) == "notrun", "\(check)")
                #expect(Self.key(late[check]).isEmpty == false, "\(check)")
            }
        }

        @Test(.hang)
        func `the key of each check holds the package from outside at the revision that check resolved`() async throws {
            let work = try Work(outside: "swiftlang/swift-syntax")
            defer { work.remove() }
            let measured = try await work.lines()
            let revisions = ["interface": "a", "readme": "a", "coverage": "b", "laws": "b", "conformances": "c"]
            for (check, revision) in revisions {
                let outside = Swift.String(measured[check]?["measurement"]["outside"] ?? .null)
                let commit = Swift.String(repeating: revision, count: 40)
                #expect(outside == (check == "conformances" ? "other/inner@\(commit) " : "") + "swiftlang/swift-syntax@\(commit)", "\(check)")
            }
            try await work.program("rule", try work.text("rule").replacing("#!/bin/sh\n", with: "").replacing("conformances)\n", with: "conformances) exit 0\n"))
            try await work.fetch()
            let unprobed = try await work.report()["conformances"]
            #expect(Swift.String(unprobed?["measurement"]["outside"] ?? .null) == "swiftlang/swift-syntax@\(Swift.String(repeating: "b", count: 40))")
        }

        @Test(.hang)
        func `SwiftPM gives the interface, read on main, and the coverage, read on the release form, what is beneath at the sweep's heads`() async throws {
            let work = try Work()
            defer { work.remove() }
            let measured = try await work.lines(resolving: true)
            #expect(Self.checks.allSatisfy { Swift.String(measured[$0]?["state"] ?? .null) == "green" }, "\(measured)")
            for name in ["core", "leaf"] {
                let pinned = try await Script.run(["git", "rev-parse", "HEAD"], in: "\(work.root)/reportpinned/\(name)")
                #expect(try Fleet::Fleet.Composition.text(at: File.Path("\(work.root)/interface.\(name)")) == "\(pinned)\n")
                #expect(try Fleet::Fleet.Composition.text(at: File.Path("\(work.root)/coverage.\(name)")) == "\(pinned)\n")
            }
        }

        @Test(.hang)
        func `a README that is not the generated one is made anew, and one that holds a person's text or is generated is not`() async throws {
            let work = try Work()
            defer { work.remove() }
            let made = File(File.Path("\(work.root)/readmes/app.md"))
            _ = try await work.lines()
            #expect(!made.stat.isFile)
            let red = try await work.lines(readme: #"{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":0}"#)
            #expect(Swift.String(red["readme"]?["state"] ?? .null) == "red")
            #expect(try Fleet::Fleet.Composition.text(at: made.path) == "# app\n")
            _ = try await work.lines(readme: #"{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":1}"#)
            #expect(!made.stat.isFile)
        }

        @Test(.hang, arguments: [true, false])
        func `a README with a person's text is kept for its licence line only where the generator renewed that line`(renews: Swift.Bool) async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0)
            try await work.program(
                "rule",
                """
                case "$*" in
                *--check*) echo '{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":1}' ;;
                *--write*) \(renews ? "echo renewed > README.md; " : "")exit 2 ;;
                *) echo '{}'; exit 2 ;;
                esac
                """
            )
            try await work.fetch()
            try Fleet.Application.Compose.write("by hand\n", at: "\(work.root)/reportfleet/app/README.md")
            let lines = try await work.report()
            #expect(Swift.String(lines["readme"]?["state"] ?? .null) == "red")
            #expect(!work.holds("readmes/app.md"))
            #expect(work.holds("readmes/licence/app.md") == renews)
            if renews { #expect(try work.text("readmes/licence/app.md") == "renewed\n") }
        }

        @Test(.hang, arguments: [("rule codes readme: rule.codes answers 503", true), ("rule codes readme: \(Fleet::Fleet.Readme.Finding.own), so", false)])
        func `a licence line that could not be renewed is told with its reason, and one that needs no renewal is not`(error: Swift.String, told: Swift.Bool) async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0)
            try await work.program(
                "rule",
                """
                case "$*" in
                *--check*) echo '{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":1}' ;;
                *--write*) echo '\(error)' >&2; exit 2 ;;
                *) echo '{}'; exit 2 ;;
                esac
                """
            )
            try await work.fetch()
            try Fleet.Application.Compose.write("by hand\n", at: "\(work.root)/reportfleet/app/README.md")
            let lines = try await work.report()
            #expect(Swift.String(lines["readme"]?["state"] ?? .null) == "red")
            #expect(Swift.String(lines["readme"]?["detail"] ?? .null).hasSuffix("; the generator's lines are not renewed: \(error)") == told)
            #expect(try work.text("reportlogs/app.readme.txt").contains(error) == told)
            #expect(!work.holds("readmes/licence/app.md"))
        }

        @Test(.hang)
        func `a package whose tests name no clause is empty, and one whose code and tests did not change keeps its line`() async throws {
            let work = try Work()
            defer { work.remove() }
            let none = try Sweep::Sweep.Check(json: try #require(try await work.lines()["standard"]))
            #expect(none.state == .empty)
            #expect(none.detail == "no test names a clause")
            #expect(try work.runs() == 0)

            let first = try Sweep::Sweep.Check(json: try #require(try await work.lines(standard: "section 1")["standard"]))
            #expect(first.state == .green)
            #expect(first.detail == "RFC 1: 2 parts, 1 shown, 1 left out, 0 not done yet")
            #expect(try work.text("reportlogs/app.standard.jsonl").hasPrefix(#"{"document":"RFC 1","#))
            #expect(work.holds("reportlogs/app.standard.txt"))
            #expect(try work.runs() == 1)
            #expect(try work.text("standard.runs").hasSuffix(" --inventory \(work.root)/inventory.json\n"))

            let kept = try Sweep::Sweep.Check(json: try #require(try await work.lines(standard: "section 1", last: first, noting: true)["standard"]))
            #expect(kept.measurement == first.measurement)
            #expect(kept.detail == first.detail)
            #expect(kept.sha != first.sha)
            #expect(try work.runs() == 0)

            _ = try await work.lines(standard: "section 2", last: first)
            #expect(try work.runs() == 1)
            _ = try await work.lines(standard: "section 1", last: first, full: true)
            #expect(try work.runs() == 1)
        }

        @Test
        func `the reports' container names its image to the run inside, for the keys`() {
            #expect(Fleet.Application.Sweep.Reports(container: "swift:6.4").contained(environment: []).naming)
        }

        static func key(_ line: JSON?) -> Swift.String { Swift.String(line?["measurement"]["key"] ?? .null) }
    }

    extension `Fleet.Application.Sweep.Reports Tests` {
        struct Work {
            let root: Swift.String
            let outside: Swift.String

            init(outside: Swift.String = "") throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-reports-key-tests", key: "", suffix: "")
                let made = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-reports-key-"))"
                try Fleet.Application.Compose.make(made)
                self.root = try Fleet.Application.Conformances.absolute(made)
                self.outside = outside
            }
        }
    }

    extension `Fleet.Application.Sweep.Reports Tests`.Work {
        static let packages = [("app", "core"), ("core", "leaf"), ("leaf", "")]

        func remove() { Fleet.Application.Sweep.remove(root) }

        func runs() throws -> Swift.Int {
            let file = File(File.Path("\(root)/standard.runs"))
            return file.stat.isFile ? try Fleet::Fleet.Composition.text(at: file.path).split(separator: "\n").count : 0
        }

        func lines(
            changing changed: Swift.String = "",
            resolving: Swift.Bool = false,
            deadline: Swift.Int = 600,
            readme: Swift.String = #"{"state":"green","README-GENERATED":0,"README-INTERFACE-STALE":0,"README-NOTICE":0}"#,
            standard: Swift.String? = nil,
            last: Sweep::Sweep.Check? = nil,
            noting: Swift.Bool = false,
            full: Swift.Bool = false
        ) async throws -> [Swift.String: JSON] {
            remove()
            let origin = "\(root)/origin/rule-codes"
            var heads: [Swift.String: Fleet.Application.Sweep.Head] = [:]
            var nodes: [Fleet::Fleet.Composition.Plan.Node] = []
            for (name, dependency) in Self.packages {
                var sha = try await Script.package(name, taking: dependency, in: "\(origin)")
                if name == changed {
                    try Fleet.Application.Compose.write("public let more = 2\n", at: "\(origin)/\(name)/Sources/\(name)_module/more.swift")
                    sha = try await Script.commit(in: "\(origin)/\(name)")
                }
                if name == "app", !outside.isEmpty {
                    let manifest = try Fleet::Fleet.Composition.text(at: File.Path("\(origin)/app/Package.swift"))
                    let taken = "dependencies: [.package(url: \"https://github.com/\(outside)\", from: \"604.0.0\"), .package("
                    try Fleet.Application.Compose.write(manifest.replacing("dependencies: [.package(", with: taken), at: "\(origin)/app/Package.swift")
                    sha = try await Script.commit(in: "\(origin)/app")
                }
                if name == "app", let standard {
                    try Fleet.Application.Compose.make("\(origin)/app/Tests")
                    try Fleet.Application.Compose.write("extension Tag { @Tag static var `\(standard)`: Self }\n", at: "\(origin)/app/Tests/Tag.swift")
                    try Fleet.Application.Compose.write(
                        #"{"placement":[{"repository":"rule-codes/app","class":"standard"}]}"#,
                        at: "\(root)/inventory.json"
                    )
                    if noting { try Fleet.Application.Compose.write("A note.\n", at: "\(origin)/app/NOTES.md") }
                    sha = try await Script.commit(in: "\(origin)/app")
                }
                heads[name] = .init(sha: sha)
                nodes.append(
                    .init(
                        name: name,
                        kind: nil,
                        files: 1,
                        dependencies: dependency.isEmpty ? [] : [dependency],
                        content: try await Script.run(["git", "rev-parse", "HEAD^{tree}"], in: "\(origin)/\(name)"),
                        outside: name == "app" && !outside.isEmpty ? [outside] : []
                    )
                )
                for folder in ["reportpinned"] + (name == "app" ? ["reportfleet"] : []) {
                    try await Fleet.Application.Sweep.fetch(name, at: .init(sha: sha), into: "\(root)/\(folder)", site: "\(root)/origin")
                }
            }
            let listed = heads.map { JSON.object([("name", .string($0.key)), ("sha", .string($0.value.sha))]) }
            try Fleet.Application.Compose.write(JSON.array(listed).serialize(), at: "\(root)/heads.json")
            try Fleet.Application.Compose.write(JSON.array(nodes.map(\.json)).serialize(), at: "\(root)/graph.json")
            try Fleet.Application.Compose.write(#"{"shards": [["app"]]}"#, at: "\(root)/checks.json")
            if let last {
                try Fleet.Application.Compose.write(JSON.object([("standard", .object([("app", last.json)]))]).serialize(), at: "\(root)/last.json")
            }
            try await program("census", resolving ? resolution("interface", scratch: ".build") : pin("a", in: "."))
            try await program(
                "rule",
                """
                case "$2" in
                readme) case "$*" in *--check*) echo '\(readme)' ;; *) echo '# app' ;; esac ;;
                coverage)
                \(resolving ? resolution("coverage", scratch: "\"$5\"") : pin("b", in: "."))
                echo '{"package":"app","state":"green","functions":1,"never executed":0,"lines":1,"lines executed":1,"tests passed":true}' ;;
                laws) echo '{"package":"app","state":"green","protocols":1,"without laws":0,"laws":1,"never executed":0,"absent":0}' ;;
                conformances)
                mkdir -p "$5/conformances/probe"
                \(pin("c", in: "$5/conformances/probe", with: "other/inner"))
                mkdir -p "$5/conformances/probe/.build/checkouts/swift-syntax"
                echo '"https://github.com/other/inner"' > "$5/conformances/probe/.build/checkouts/swift-syntax/Package.swift"
                echo '{"package":"app","state":"green","types":1}' ;;
                standard)
                echo "$*" >> '\(root)/standard.runs'
                echo '{"document":"RFC 1","state":"green","clauses":2,"shown":1,"left out":1,"not done yet":0,"findings":0}' ;;
                esac
                """
            )

            return try await report(deadline: deadline, full: full)
        }

        func fetch() async throws {
            for (name, head) in try Fleet.Application.Sweep.heads("\(root)/heads.json") where name == "app" {
                try await Fleet.Application.Sweep.fetch(name, at: .init(sha: head.sha), into: "\(root)/reportfleet", site: "\(root)/origin")
            }
        }

        func change(_ name: Swift.String, _ fields: [Swift.String: JSON]) throws {
            let heads = try Fleet.Application.Sweep.read("\(root)/heads.json").array ?? []
            let changed = heads.map { head in
                guard Swift.String(head["name"]) == name else { return head }
                return .object((head.object ?? []).filter { fields[$0.key] == nil }.map { ($0.key, $0.value) } + fields.sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
            }
            try Fleet.Application.Compose.write(JSON.array(changed).serialize(), at: "\(root)/heads.json")
        }

        func text(_ file: Swift.String) throws -> Swift.String { try Fleet::Fleet.Composition.text(at: File.Path("\(root)/\(file)")) }

        func holds(_ file: Swift.String) -> Swift.Bool { File.System.Stat.exists(at: File.Path("\(root)/\(file)")) }

        func report(
            deadline: Swift.Int = 600,
            full: Swift.Bool = false,
            census: Swift.Bool = true,
            run: Swift.String = "",
            tests: Swift.String = ""
        ) async throws -> [Swift.String: JSON] {
            var reports = Fleet.Application.Sweep.Reports(
                shard: 1,
                work: root,
                rule: "\(root)/rule",
                census: census ? "\(root)/census" : "",
                run: run,
                deadline: deadline,
                tests: tests,
                image: "machine",
                full: full
            )
            try await reports.run()

            var lines: [Swift.String: JSON] = [:]
            for check in `Fleet.Application.Sweep.Reports Tests`.checks + ["standard"] {
                lines[check] = try JSON.parse(try Fleet::Fleet.Composition.text(at: File.Path("\(root)/\(check)-1.jsonl")))
            }
            return lines
        }

        private func pin(_ digit: Swift.String, in folder: Swift.String, with more: Swift.String...) -> Swift.String {
            guard !outside.isEmpty else { return ":" }
            let revision = Swift.String(repeating: digit, count: 40)
            let entries = ([outside] + more).map { #"{"identity":"outside","location":"https://github.com/\#($0)","state":{"revision":"\#(revision)"}}"# }
            let pins = #"{"pins":[\#(entries.joined(separator: ","))]}"#
            return "echo '\(pins)' > \"\(folder)/Package.resolved\""
        }

        private func resolution(_ check: Swift.String, scratch: Swift.String) -> Swift.String {
            """
            swift package --scratch-path \(scratch) resolve >&2 || exit 2
            for name in core leaf; do git -C \(scratch)/checkouts/$name rev-parse HEAD > '\(root)'/\(check).$name; done
            """
        }

        func program(_ name: Swift.String, _ body: Swift.String) async throws {
            try Script.install("#!/bin/sh\n\(body)\n", at: "\(root)/\(name)")
        }
    }

    extension `Fleet.Application.Sweep.Reports Tests` {
        typealias Reports = Fleet.Application.Sweep.Reports

        static func said(_ line: JSON?) -> Swift.String { "\(Swift.String(line?["state"] ?? .null)): \(Swift.String(line?["detail"] ?? .null))" }

        @Test(.hang)
        func `a repository that cannot be fetched, and one with such a dependency, is notrun with the reason in a log`() async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0)
            try work.change("leaf", ["owner": "no\u{0}owner"])
            Fleet.Application.Sweep.remove("\(work.root)/reportpinned/leaf")
            let below = try await work.report()
            #expect(below.values.allSatisfy { Self.said($0) == "notrun: a dependency could not be fetched at the sweep's head" })
            #expect(try work.text("reportlogs/app.fetch.txt").contains("is no remote of leaf"))
            #expect(!work.holds("reportfleet/app"))
            try work.change("app", ["owner": "no\u{0}owner"])
            let own = try await work.report()
            #expect(own.values.allSatisfy { Self.said($0) == "notrun: not fetched" })
            #expect(own.values.allSatisfy { !Self.key($0).isEmpty })
        }

        @Test(.hang)
        func `a package that takes a repository this runner cannot read has only its README checked`() async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0, standard: "section 1")
            try work.change("app", ["unreadable": true])
            try await work.fetch()
            let lines = try await work.report()
            for kind in ["interface", "coverage", "laws", "conformances", "standard"] {
                #expect(Self.said(lines[kind]) == "notrun: it takes a repository this runner cannot read", "\(kind)")
            }
            #expect(Self.said(lines["readme"]) == "green: the README is the generated one")
            #expect(!work.holds("reportlogs/app.coverage.txt"))
        }

        @Test(.hang)
        func `without census the interface is not read, and a red README is not judged`() async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0, readme: #"{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0}"#)
            try await work.fetch()
            let lines = try await work.report(census: false, run: "runs/1")
            #expect(Self.said(lines["interface"]) == "notrun: no census program was given")
            #expect(Self.said(lines["readme"]) == "notrun: no interface of this head was read, so its README is not judged")
            #expect(Swift.String(lines["coverage"]?["state"] ?? .null) == "green")
            #expect(!work.holds("readmes/app.md"))
            #expect(!work.holds("reports/coverage/app.json"))
        }

        @Test(.hang)
        func `a checkout from which no release form is made keeps its interface and README`() async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0, standard: "section 1")
            try await work.program("census", "touch .git/index.lock")
            try await work.fetch()
            let lines = try await work.report()
            #expect(Self.said(lines["interface"]) == "green: the interface is read")
            #expect(Swift.String(lines["readme"]?["state"] ?? .null) == "green")
            for kind in ["coverage", "laws", "conformances", "standard"] { #expect(Self.said(lines[kind]) == "notrun: no release form", "\(kind)") }
            #expect(try work.text("reportlogs/app.fetch.txt").contains("cannot derive the release form"))
        }

        @Test(.hang)
        func `each command's output is kept in a log, and a README the generator fails on is not written`() async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0)
            try await work.program(
                "rule",
                """
                echo "$2" >&2
                echo "$*" >> '\(work.root)/asked'
                case "$*" in
                *--check*) echo '{"state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-HANDWRITTEN":0}' ;;
                *readme*) echo half; exit 1 ;;
                *) echo '{}'; exit 2 ;;
                esac
                """
            )
            try await work.program("census", "echo reading >&2")
            try await work.fetch()
            let lines = try await work.report()
            #expect(!work.holds("readmes/app.md"))
            #expect(Self.said(lines["interface"]) == "green: reading")
            #expect(try work.text("reportlogs/app.interface.txt") == "reading\n")
            let checking = "codes readme --repository rule-codes/app --check --json --interface \(work.root)/reports/interface/app.json"
            #expect(try work.text("asked").hasPrefix("\(checking)\n\(checking.replacing(" --check --json", with: ""))\ncodes coverage "))
            #expect(try work.text("reportlogs/app.readme.txt").hasSuffix("readme\n"))
            for kind in ["coverage", "laws", "conformances"] {
                #expect(Self.said(lines[kind]) == "notrun: \(kind)")
                #expect(try work.text("reportlogs/app.\(kind).jsonl") == "{}\n")
                #expect(try work.text("reportlogs/app.\(kind).txt") == "\(kind)\n")
            }
        }

        @Test(.hang)
        func `with a run the records of the coverage, the conformances and the tests asked for are written by census`() async throws {
            let work = try Work()
            defer { work.remove() }
            try await Self.scene(in: work, held: false)
            let ended = try await Self.ended(work, tests: "app", with: .exitCode(0))
            let root = "WORK/reportfleet/app"
            func asked(_ kind: Swift.String, _ lines: Swift.String) -> Swift.String {
                "report --kind \(kind) --repository rule-codes/app --run runs/1 --platform linux --out WORK/reports/\(kind)/app.json \(root) WORK/reportlogs/app.\(lines).jsonl"
            }
            #expect(
                try work.text("asked").split(separator: "\n").map { Swift.String($0).replacing(work.root, with: "WORK") } == [
                    "interface --repository rule-codes/app --run runs/1 --platform linux --out WORK/reports/interface/app.json \(root)",
                    asked("coverage", "coverage"), asked("conformances", "conformances"), asked("tests", "tests"),
                    "interface --repository rule-codes/app --run runs/1 --platform linux --tag 1.1.0 --out WORK/reports/interface/app.tag.json WORK/reportfleet/tags/app",
                ]
            )
            #expect(ended.contains("\napp: interface green, readme green, coverage green (0 of 1 functions never ran; 1 of 1 lines ran), laws green ("))
            #expect(ended.contains("\nshard 1: 1 repositories in "))
            #expect(ended.contains("app: tests counted in "))
            #expect(work.holds("reports/tests"))
            #expect(ended.contains(" s, exit 1\n"))
            #expect(ended.contains("app: the interface at the tag 1.1.0 is read\n"))
            #expect(try work.text("reportlogs/app.tests.jsonl") == "{\"tests\":1}\n")
            #expect(try work.text("reportlogs/app.tests.txt") == "counting\n")
            #expect(!work.holds("reportlogs/app.coverage.report.txt"))
            #expect(!work.holds("reportlogs/app.tests.report.txt"))
            #expect(!work.holds("reportfleet/tags/app"))
        }

        @Test(.hang)
        func `a record that census does not write is told in a log, and a tag that cannot be read in the output`() async throws {
            let work = try Work()
            defer { work.remove() }
            try await Self.scene(in: work, held: false)
            try await work.program("census", "[ \"$1\" = report ] || case \"$*\" in *--tag*) ;; *) exit 0 ;; esac; echo \"no $3\" >&2; exit 4")
            let ended = try await Self.ended(work, tests: "app", with: .exitCode(0))
            for kind in ["coverage", "conformances", "tests"] { #expect(try work.text("reportlogs/app.\(kind).report.txt") == "no \(kind)\n") }
            #expect(ended.contains("app: the interface at its version tag is not read: census interface ended with 4 at the tag 1.1.0\n"))
            #expect(try work.text("reportlogs/app.tag.txt") == "no rule-codes/app\n")
        }

        @Test(.hang, arguments: [true, false])
        func `a tag that census holds is not read again, and tags that cannot be listed are named`(_ held: Swift.Bool) async throws {
            let work = try Work()
            defer { work.remove() }
            try await Self.scene(in: work, held: held)
            if !held {
                try Script.install(try work.text("bin/git").replacing("; printf ", with: "; echo offline >&2; exit 128; printf "), at: "\(work.root)/bin/git")
                try await Scene(root: work.root).program("curl", "exit 22")
            }
            let ended = try await Self.ended(work, with: .exitCode(0))
            #expect(ended.contains("its tags could not be listed: offline") == !held)
            #expect(ended.contains("rule codes sweep reports: every version tag is read again: ") == !held)
            #expect(try !work.text("asked").contains("--tag"))
            #expect(!work.holds("reportlogs/app.tests.txt"))
        }

        @Test(.hang)
        func `when the tests cannot be counted the line of the repository stands`() async throws {
            let work = try Work()
            defer { work.remove() }
            try await Self.scene(in: work)
            try Fleet.Application.Compose.make("\(work.root)/reportlogs/app.tests.jsonl")
            let ended = try await Self.ended(work, tests: "app", with: .exitCode(0))
            #expect(ended.contains("app: tests not counted: cannot write "))
            #expect(ended.contains("\napp: interface green, "))
            #expect(!work.holds("reportlogs/app.tests.txt"))
            Fleet.Application.Sweep.remove("\(work.root)/reportlogs/app.tests.jsonl")
            try await work.fetch()
            _ = try await work.report(tests: "app")
            #expect(try work.text("reportlogs/app.tests.jsonl") == "{\"tests\":1}\n")
            #expect(try !work.text("asked").contains("--kind tests"))
            try Fleet.Application.Compose.write("no graph", at: "\(work.root)/graph.json")
            Fleet.Application.Sweep.remove("\(work.root)/reportlogs/app.tests.jsonl")
            try await work.fetch()
            #expect(try await Self.ended(work, tests: "app", with: .exitCode(0)).contains("rule codes sweep reports: no tests are counted: "))
            #expect(!work.holds("reportlogs/app.tests.jsonl"))
        }

        @Test(.hang)
        func `the lines a frozen list keeps are used again at the list's commit`() async throws {
            let work = try Work()
            defer { work.remove() }
            _ = try await work.lines(deadline: 0)
            let entries = try Fleet.Application.Sweep.heads("\(work.root)/heads.json").map { name, head in
                Sweep::Sweep.List.Entry(name: name, commit: try #require(Git.Object.ID(rawValue: head.sha)))
            }
            try Fleet.Application.Compose.write(try Sweep::Sweep.List(entries).text, at: "\(work.root)/list.json")
            try await work.fetch()
            let first = try await work.report()
            for kind in Self.checks + ["standard"] {
                try Fleet.Application.Compose.write(try work.text("keyed-\(kind)--reports-1.jsonl"), at: "\(work.root)/listed-\(kind).jsonl")
            }
            try await work.program("rule", "exit 9")
            let again = try await work.report()
            for kind in Self.checks + ["standard"] {
                #expect(Self.said(again[kind]).hasPrefix(Self.said(first[kind]) + " (reused from "), "\(kind)")
                #expect(Self.key(again[kind]) == Self.key(first[kind]), "\(kind)")
            }
            #expect(throws: Fleet.Error.self) { try Reports.lines(Swift.Array(repeating: JSON.null, count: 6)) }
            #expect(throws: Fleet.Error.self) { try Reports.lines([]) }
        }

        @Test func `the command takes its shard, its work and the programs it runs`() throws {
            let words = ["2", "--work", "w", "--rule", "r", "--census", "c", "--run", "u", "--deadline", "9", "--container", "i", "--seccomp", "s", "--image", "m", "--tests", "a b", "--full"]
            let reports = try Command.parse(Reports.self, from: words, initial: .init())
            #expect([reports.shard, reports.deadline] == [2, 9])
            #expect([reports.work, reports.rule, reports.census, reports.run, reports.container, reports.seccomp, reports.image, reports.tests] == ["w", "r", "c", "u", "i", "s", "m", "a b"])
            #expect(reports.full)
            #expect(Reports.configuration.name == "reports")
        }

        @Test func `a repository without a head, and heads or a graph that do not name it, end the command with 2`() async throws {
            let scene = try Scene()
            defer { scene.remove() }
            try scene.write(#"{"shards": [["app"]]}"#, at: "checks.json")
            try scene.write("[]", at: "heads.json")
            let result = await #expect(processExitsWith: .exitCode(2), observing: [\.standardErrorContent]) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    var reports = Reports(work: scene.root)
                    try await reports.run()
                }
            }
            let said = Swift.String(decoding: try #require(result).standardErrorContent, as: UTF8.self).split(separator: "\n")
            #expect(said.first?.hasPrefix("rule codes sweep reports: nothing beneath a package is pinned: ") == true)
            #expect(said.last == "rule codes sweep reports: heads.json gives no commit of app")
        }

        @Test func `the time that is left bounds a check, from half an hour to two hours`() {
            #expect([-5, 1800, 1801, 7200, 7201].map { Reports.bounded(left: .seconds($0)) } == [1800, 1800, 1801, 7200, 7200].map { .seconds($0) })
        }

        @Test func `a command ended by a signal has its number after 128, and one that cannot start is an error`() async throws {
            let killed = try await Reports.run(["sh", "-c", "echo out; echo err >&2; kill -9 $$"], in: "/tmp")
            #expect(killed == (137, "out\n", "err\n"))
            #expect(try await Reports.run(["sh", "-c", "pwd; exit 3"], in: "/").code == 3)
            let error = await #expect(throws: Fleet.Error.self) { try await Reports.run(["true"], in: "/no such folder") }
            #expect(error?.description.hasPrefix("cannot run true: ") == true)
        }

        @Test func `the kept line of the check standard counts only for its owner and its key, and a folder without git is refused`() async throws {
            let work = try Work()
            defer { work.remove() }
            #expect(try Reports.last(in: work.root).isNull)
            let first = try Sweep::Sweep.Check(json: try #require(try await work.lines(standard: "section 1")["standard"]))
            let origin = "\(work.root)/origin/rule-codes/app"
            func known(_ last: JSON, owner: Swift.String = "rule-codes") async throws -> Sweep::Sweep.Check? {
                let measuring = Fleet.Application.Sweep.Measuring(graph: [:], version: first.measurement?.compiler ?? "", machine: "")
                return try await Reports.standard("app", owner: owner, sha: first.sha, in: origin, last: last, inventory: "\(work.root)/inventory.json", measuring: measuring).known
            }
            #expect(try await known(first.json) == first)
            #expect(try await known(first.json, owner: "other") == nil)
            #expect(try await known(["name": 1]) == nil)
            #expect(try await known(.null) == nil)
            let bare = "\(work.root)/bare"
            try Fleet.Application.Compose.make(bare)
            let error = await #expect(throws: Fleet.Error.self) {
                try await Reports.standard("bare", owner: "", sha: first.sha, in: bare, last: .null, inventory: "", measuring: .init(graph: [:], version: "", machine: ""))
            }
            #expect(error?.description.hasPrefix("git cannot read the tree of bare: ") == true)
        }

        @Test func `a shard the work does not hold ends the command with 2`() async throws {
            let scene = try Scene()
            defer { scene.remove() }
            try scene.write(#"{"shards": [["app"]]}"#, at: "checks.json")
            for shard in [0, 2, 1] {
                if shard == 1 { try scene.write("{}", at: "checks.json") }
                let result = await #expect(processExitsWith: .exitCode(2), observing: [\.standardErrorContent]) { [scene = scene as Scene, shard = shard as Swift.Int] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        var reports = Reports(shard: shard, work: scene.root)
                        try await reports.run()
                    }
                }
                #expect(Swift.String(decoding: try #require(result).standardErrorContent, as: UTF8.self) == "rule codes sweep reports: checks.json has no shard \(shard)\n")
            }
        }

        @Test func `with an image the shard runs in its container, and the command ends as the container does`() async throws {
            let scene = try Scene()
            defer { scene.remove() }
            try await scene.program("docker", "[ \"$1\" = run ] || exit 0; printf '%s\\n' \"$@\" > '\(scene.root)/asked'; exit 7")
            await #expect(processExitsWith: .exitCode(7)) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    for name in Fleet.Application.Sweep.Container.database + ["GITHUB_ACTIONS"] { try Environment.write.unset(name) }
                    try Environment.write("POSTGRES_HOST", to: "localhost")
                    var reports = Reports(container: "swift:6.4")
                    try await reports.run()
                }
            }
            #expect(try scene.text("asked").split(separator: "\n").prefix(6) == ["run", "--rm", "--network", "host", "-e", "POSTGRES_HOST"])
        }

        static func scene(in work: Work, held: Swift.Bool = true) async throws {
            _ = try await work.lines(deadline: 0)
            try await work.fetch()
            let scene = Scene(root: work.root)
            try Fleet.Application.Compose.make("\(work.root)/bin")
            let sha = try #require(try Fleet.Application.Sweep.heads("\(work.root)/heads.json")["app"]).sha
            let rule = try work.text("rule").replacing("esac\n", with: "test) echo counting >&2; echo '{\"tests\":1}'; exit 1 ;;\nesac\n")
            try await work.program("rule", rule.replacing("#!/bin/sh\n", with: ""))
            try await work.program("census", "echo \"$*\" >> '\(work.root)/asked'")
            let git = try await scene.run(["sh", "-c", "command -v git"])
            try await scene.program("git", "[ \"$1\" = ls-remote ] || exec '\(git)' \"$@\"; printf '\(sha)\\trefs/tags/1.0.0\\n\(sha)\\trefs/tags/1.1.0\\n'")
            let row = #"{"repository":"rule-codes/app","tag":{"name":"\#(held ? "1.1.0" : "1.0.0")","head":"\#(sha)"}}"#
            try await scene.program("curl", "echo '{\"ready\":[\(row)]}'")
        }

        static func ended(_ work: Work, tests: Swift.String = "", with code: ExitTest.Condition) async throws -> Swift.String {
            let result = await #expect(processExitsWith: code, observing: [\.standardOutputContent, \.standardErrorContent]) {
                [root = work.root as Swift.String, tests = tests as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Scene(root: root).enter()
                    try Scene.redirect("\(root)/origin/")
                    var reports = Reports(shard: 1, work: root, rule: "\(root)/rule", census: "\(root)/census", run: "runs/1", tests: tests, image: "machine")
                    try await reports.run()
                }
            }
            let ended = try #require(result)
            return Swift.String(decoding: ended.standardOutputContent + ended.standardErrorContent, as: UTF8.self)
        }
    }
#endif

#if Command && !os(Windows)
    extension `Fleet.Application.Sweep.Reports Tests` {
        @Test(.hang)
        func `what the inventory leaves out of a tagged document is part of the key of the check standard`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("@Tag static var `section 1`: Tag\n", to: "app/Tests/A Tests/A.swift")
            let sha = try await stage.repository("app")
            try stage.write(#"{"entries":[]}"#, to: "classes")
            try stage.tool("curl", "case \"$*\" in *\(Fleet.Inventory.catalogue)) cat '\(stage.root)/classes';; *) cat '\(stage.root)/placement';; esac")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, sha = sha as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let identifier = try #require(Git.Object.ID(rawValue: sha))
                    func key(leaving what: Swift.String) async throws -> Sweep::Sweep.Measurement {
                        try Fleet.Application.Compose.write(
                            #"{"placement":[{"repository":"rule-codes/app","class":"standard","excludes":[{"what":["\#(what)"],"reason":"advice","detail":"It asks nothing."}]}]}"#,
                            at: "\(root)/placement"
                        )
                        return try await Fleet.Application.Sweep.Reports.standard(
                            "app",
                            owner: "rule-codes",
                            sha: identifier,
                            in: "\(root)/app",
                            last: .null,
                            inventory: "",
                            measuring: .init(graph: [:], version: "", machine: "")
                        ).key
                    }
                    let first = try await key(leaving: "section 1")
                    #expect(try await key(leaving: "section 2") != first)
                    #expect(try await key(leaving: "section 1") == first)
                }
            }
        }
    }
#endif
