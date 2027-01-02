#if Command
    import Fleet_Command_Test_Support
    import Byte
    import Cardinal
    import Command
    import Environment
    import File_System
    import Git
    import Git_Client
    import Guidance
    import JSON
    import Fleet
    import Fleet_Checkout
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Context {
        @Suite(.tested) struct Test {
            static let answer = Guidance.Answer(
                parts: [
                    .init(id: "rule-codes-sql", text: "Write one statement per question.\n", facts: ["depends on sql", "writes source"]),
                    .init(id: "rule-codes-architecture/references/order", text: "Work top to bottom.", facts: []),
                ],
                past: Cardinal(2)
            )

            static func stand(in root: Swift.String) throws -> Swift.String {
                let bytes = try Self.answer.json.serialize(as: [Byte].self)
                let text = "{\"release\":\"2026.12.20\"," + Swift.String(decoding: bytes.dropFirst(), as: Swift.UTF8.self)
                try Fleet.Application.Rename.write(text, to: Fleet.Application.Compose.path("\(root)/guidance.json"))
                return "file://\(root)/guidance.json"
            }

            typealias Fixture = Fleet.Application.Lint.Comparison.Fixture

            static let root = """
                let package = Package(name: "kit", dependencies: [
                    .package(url: "https://github.com/rule-codes/sql", branch: "main"),
                    .package(url: "https://github.com/rule-codes/json.git", branch: "main"),
                ], targets: [.target(name: "Kit"), .testTarget(name: "Kit Tests")])
                """

            static let leaf = """
                let package = Package(name: "leaf", dependencies: [
                    .package(url: "https://github.com/rule-codes/html", branch: "main"),
                ], targets: [.target(name: "Leaf")])
                """

            static let both = ["Package.swift": root, "Leaf/Package.swift": leaf, "Tests/Kit Tests/Fixtures/Package.swift": leaf]

            static func checkout(manifests: [Swift.String: Swift.String]) throws -> Fixture {
                let fixture = try Fixture()
                for folder in ["Sources/Kit", "Leaf/Sources/Leaf", "Tests/Kit Tests/Fixtures", "noticeboard-app"] {
                    for place in [fixture.upstream, fixture.checkout] {
                        try File.Directory(File.Path("\(place)/\(folder)")).create.recursive()
                    }
                }
                for (path, text) in manifests { try Fixture.write(text, to: path, in: fixture.upstream) }
                try Fixture.commit("manifests", at: fixture.upstream)
                try Fixture.run(["pull", "--quiet"], at: fixture.checkout)
                try Fixture.run(["remote", "set-url", "origin", "https://github.com/rule-codes/kit.git"], at: fixture.checkout)
                return fixture
            }

            static func work(
                at folder: Swift.String? = nil,
                in fixture: Fixture,
                paths: [Swift.String] = [],
                targets: [Swift.String] = [],
                kinds: [Swift.String] = []
            ) throws -> (place: Fleet.Application.Context.Place, work: Fleet.Application.Context.Work) {
                let directory = folder.map { File.Path("\(fixture.checkout)/\($0)") } ?? fixture.checkout
                let place = try Fleet.Application.Context.Place(at: directory, paths: paths)
                let work = try Fleet.Application.Context.Work(targets: targets, kinds: kinds, place: place, among: ["Kit", "Kit Tests"])
                return (place, work)
            }

            @Test(.tested) func `the checkout holds origin's repository, the manifest's dependencies and the stated targets and kinds`() throws {
                let fixture = try Self.checkout(manifests: Self.both)
                defer { try? fixture.root.delete.recursive() }
                let (place, work) = try Self.work(in: fixture, targets: ["Kit"], kinds: ["test", "source"])
                #expect(Fleet.Application.Context.line(of: place) == "Context of rule-codes/kit, the package at the top of the checkout.")
                #expect(work.line == "Work, as stated: target Kit; kind source, test.")
                #expect(
                    Fleet.Application.Context.checkout(of: place, work: work)
                        == Fleet.Checkout(
                            repository: .init(owner: "rule-codes", name: "kit"),
                            dependencies: ["json", "sql"],
                            targets: ["Kit"],
                            kinds: [.source, .test],
                            leaf: .root,
                            store: true,
                            facts: [.init(name: "Kit")]
                        )
                )
                #expect(
                    Fleet.Application.Context.stated(by: Fleet.Application.Context.checkout(of: place, work: work))
                        == ["The manifest says: leaf root; the package has a store.", "Target Kit: own packages none; reach none."]
                )
                #expect(throws: Fleet.Error.self) { try Self.work(in: fixture, kinds: ["readme"]) }
            }

            @Test(.tested) func `a folder of a nested package gives that package and its dependencies`() throws {
                let fixture = try Self.checkout(manifests: Self.both)
                defer { try? fixture.root.delete.recursive() }
                let (place, work) = try Self.work(at: "Leaf/Sources/Leaf", in: fixture)
                #expect(place.folder == "Leaf")
                #expect(place.packages == [".", "Leaf"])
                let checkout = Fleet.Application.Context.checkout(of: place, work: work)
                #expect(checkout.dependencies == ["html"])
                #expect(checkout.folder?.description == "Leaf")
                #expect(try Self.work(at: "Sources/Kit", in: fixture).place.folder?.isEmpty == true)
            }

            @Test(.tested) func `the query names the folder of a nested package, and none for the package at the top`() throws {
                let fixture = try Self.checkout(manifests: ["Package.swift": Self.root, "noticeboard-app/Package.swift": Self.leaf])
                defer { try? fixture.root.delete.recursive() }
                try Fixture.run(["remote", "set-url", "origin", "https://github.com/rule-works/noticeboard.git"], at: fixture.checkout)
                func query(_ path: Swift.String) throws -> Swift.String {
                    let (place, work) = try Self.work(in: fixture, paths: [path])
                    return Fleet.Application.Context.checkout(of: place, work: work).query
                }
                let nested = try query("noticeboard-app/Sources/Noticeboard App/Noticeboard.Launch.swift")
                #expect(nested.hasPrefix("repository=rule-works/noticeboard&folder=noticeboard-app&"))
                #expect(try !query("Sources/Noticeboard/Noticeboard.swift").contains("folder="))
            }

            @Test(.tested) func `the paths give the package, the targets and the kinds, whether the files exist or not`() throws {
                let fixture = try Self.checkout(manifests: Self.both)
                defer { try? fixture.root.delete.recursive() }
                let (place, work) = try Self.work(in: fixture, paths: ["Leaf/Sources/Leaf/New.swift", "Leaf/Tests/Leaf Tests/New Tests.swift"])
                #expect(place.folder == "Leaf")
                #expect(work.targets == ["Leaf", "Leaf Tests"])
                #expect(work.kinds == [.source, .test])
                let inner = try Self.work(at: "Leaf/Sources", in: fixture, paths: ["../Package.swift", "Leaf"])
                #expect(inner.place.folder == "Leaf")
                #expect(inner.work.targets == ["Leaf"])
                #expect(inner.work.kinds == [.manifest, .source])
                let below = try Self.work(in: fixture, paths: ["Tests/Kit Tests/Fixtures/A.swift"])
                #expect(below.place.folder?.isEmpty == true)
                #expect(below.work.targets == ["Kit Tests"])
                #expect(throws: Fleet.Error.self) { try Self.work(in: fixture, paths: ["Sources/Kit/A.swift", "Leaf/Package.swift"]) }
                #expect(throws: Fleet.Error.self) { try Self.work(in: fixture, paths: ["../elsewhere.swift"]) }
            }

            @Test(.tested) func `without a statement the changed files of the package are the work`() throws {
                let fixture = try Self.checkout(manifests: Self.both)
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("let new = 1\n", to: "Leaf/Sources/Leaf/New.swift", in: fixture.checkout)
                let root = try Self.work(in: fixture).work
                #expect(root.kinds.isEmpty)
                #expect(root.line.contains("nothing stated, and the only changed Swift files are in other packages: Leaf"))
                let leaf = try Self.work(at: "Leaf", in: fixture).work
                #expect(leaf.targets == ["Leaf"])
                #expect(leaf.kinds == [.source])
                #expect(
                    leaf.line
                        == "Work, read from the 1 Swift file that differs from where the branch left origin/main: target Leaf; kind source."
                )
            }

            @Test(.tested) func `with nothing stated and nothing changed it is every kind, and the targets are named`() throws {
                let fixture = try Self.checkout(manifests: Self.both)
                defer { try? fixture.root.delete.recursive() }
                let work = try Self.work(in: fixture).work
                #expect(work.targets.isEmpty)
                #expect(work.kinds.isEmpty)
                #expect(work.line.hasPrefix("Work: nothing stated, and no Swift file differs"))
                #expect(work.line.contains("this is for every kind of file"))
                #expect(work.line.hasSuffix("Targets: Kit, Kit Tests."))
            }

            @Test(.tested, .hang) func `a checkout without a package at this place names the folders that hold one`() async throws {
                let fixture = try Self.checkout(manifests: ["Leaf/Package.swift": Self.leaf])
                defer { try? fixture.root.delete.recursive() }
                let address = try Self.stand(in: "\(fixture.root.path)")
                let answer = try await Fleet.Application.Context().answer(at: fixture.checkout, asking: address)
                #expect(answer.code == 0)
                #expect(answer.text.hasPrefix("Context of rule-codes/kit, with no package: "))
                #expect(answer.text.contains("no dependencies are stated. Folders that hold one: Leaf."))
                #expect(answer.text.contains("## rule-codes-sql"))
                #expect(answer.text.contains("# Rules a tool checks: `rule codes lint` reports a breach\n\nLint judges a package, and there is none here. Run this command in one of these folders"))
            }

            @Test(.tested, .hang) func `a silent host is said first in its part, the rules a tool checks still follow, and the exit status is 1`() async throws {
                let fixture = try Self.checkout(manifests: ["Leaf/Package.swift": Self.leaf])
                defer { try? fixture.root.delete.recursive() }
                let answer = try await Fleet.Application.Context().answer(at: fixture.checkout, asking: "file://\(fixture.root.path)/none.json")
                #expect(answer.code == 1)
                #expect(answer.text.contains("# Rules no tool checks: hold them in mind\n\nno guidance was received: "))
                #expect(answer.text.contains("# Rules a tool checks: `rule codes lint` reports a breach\n\nLint judges a package"))
            }

            @Test(.tested) func `past the bound the rules are counted and the command that prints them is named`() {
                let listing = Fleet.Application.Context.Listing(
                    listed: "bundle rule: 2 of 2 rules\n\n== 1 rules written\n\na (error): A.\n\n== 1 rules\n\nb (warning): B.\n",
                    notes: ["a note"]
                )
                #expect(listing.rules == 2)
                let again = Fleet.Application.Context(paths: ["Sources/A b/C.swift"], targets: ["It's"], kinds: ["source"]).again
                #expect(again == #"rule codes context --part rules --target 'It'\''s' --kind 'source' 'Sources/A b/C.swift'"#)
                func composed(_ bound: Swift.Int) -> (text: Swift.String, code: Swift.Int32) {
                    Fleet.Application.Context.composed(head: "head\n", texts: .success("texts\n"), rules: .success(listing), bound: bound, again: again)
                }
                let whole = composed(.max)
                #expect(whole.text.contains("a note\n\nbundle rule: 2 of 2 rules"))
                #expect(composed(whole.text.count).text == whole.text)
                let counted = composed(whole.text.dropLast().count)
                #expect(counted.code == 0)
                #expect(counted.text.hasPrefix("head\n\n# Rules no tool checks: hold them in mind\n\ntexts\n"))
                #expect(counted.text.contains("\n# Rules a tool checks: `rule codes lint` reports a breach\n\nNot printed: 2 rules in "))
                #expect(counted.text.contains(again))
                #expect(!counted.text.contains("a (error)"))
            }

            @Test(.tested) func `the command takes paths, targets, kinds and a part`() throws {
                let command = try Command.parse(
                    Fleet.Application.CLI.self,
                    from: ["context", "Sources/A/B.swift", "--target", "A", "--kind", "source", "--part", "rules"],
                    initial: .init(Fleet.Application.Lint())
                )
                let context = try #require(command.step as? Fleet.Application.Context)
                #expect(context.paths == ["Sources/A/B.swift"])
                #expect(context.targets == ["A"])
                #expect(context.kinds == ["source"])
                #expect(Fleet.Application.Context.Part.stated(context.part) == .rules)
                #expect(Fleet.Application.Context.Part.stated("") == nil)
                #expect(Fleet.Application.Context.Part.stated("texts") == .texts)
                #expect(Fleet.Application.Context.Part.stated("rule-codes-sql/QF1-QF16") == .one("rule-codes-sql/QF1-QF16"))
            }

            @Test(.tested) func `an answer from the address prints as markdown, each part under its id with its reason`() throws {
                let root = "/tmp/rule-context-answer-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Allocations.create(root)
                let address = try Self.stand(in: root)
                let repository = Fleet.Repository.Slug(owner: "rule-codes", name: "kit")
                let checkout = Fleet.Checkout(repository: repository, dependencies: ["sql"], kinds: [.source])
                let text = try Fleet.Application.Context.asked(address, checkout: checkout)
                #expect(
                    try Fleet.Application.Context.markdown(text, repository: repository)
                        == """
                        Guidance of release 2026.12.20 for rule-codes/kit.
                        Facts that fit: depends on sql, writes source.

                        ## rule-codes-sql

                        Fits because: depends on sql, writes source.

                        Write one statement per question.

                        ## rule-codes-architecture/references/order

                        Fits: always.

                        Work top to bottom.

                        ## Not sent

                        2 parts that fit: past the bound of bytes of one answer.

                        """
                )
            }

            @Test(.tested) func `parts the answer could not judge are named, never counted as none`() throws {
                let text = #"{"release":"2026.12.22","class":null,"unknown":["rule-codes-architecture","rule-codes-forks"],"parts":[],"past":0}"#
                let markdown = try Fleet.Application.Context.markdown(text, repository: .init(owner: "rule-works", name: "kit"))
                #expect(markdown.contains("## Not judged"))
                #expect(markdown.contains("The public census states no class for rule-works/kit"))
                #expect(markdown.contains("rule-codes-architecture, rule-codes-forks"))
            }

            @Test(.tested) func `a part that was not judged names the classes that would make it fit`() throws {
                let text = #"{"release":"r","unknown":[{"id":"rule-codes-forks","classes":["fork"]},{"id":"R11","classes":["statute","film"]}],"parts":[],"past":0}"#
                let markdown = try Fleet.Application.Context.markdown(text, repository: .init(owner: "rule-works", name: "kit"))
                #expect(markdown.contains("rule-codes-forks (fits a repository of class fork), R11 (fits a repository of class statute or film)"))
            }

            @Test(.tested) func `an address that does not answer fails, and says no guidance was received`() {
                let checkout = Fleet.Checkout(repository: .init(owner: "rule-codes", name: "kit"))
                let address = "file:///tmp/rule-context-none-\(Swift.UInt.random(in: 0...Swift.UInt.max))/guidance.json"
                #expect {
                    try Fleet.Application.Context.asked(address, checkout: checkout)
                } throws: { error in
                    "\(error)".hasPrefix("no guidance was received: ")
                }
            }

            @Test(.tested) func `a reply that is not an answer says no guidance was received`() {
                #expect {
                    try Fleet.Application.Context.markdown("<html>", repository: .init(owner: "a", name: "b"))
                } throws: { error in
                    "\(error)".hasPrefix("no guidance was received")
                }
            }
        }
    }

    extension Fleet.Application.Context.Test {
        typealias Place = Fleet.Application.Context.Place

        static func given(_ name: Swift.String) throws -> Swift.String {
            let here = "Fleet Command Lint Tests/Fleet.Application.Context Tests.swift"
            return try Fleet.Composition.text(at: File.Path("\(#filePath)".replacing(here, with: "Fixtures/Guidance/\(name).json")))
        }

        static func printed(
            _ name: Swift.String,
            reading texts: [Swift.String] = [],
            asked: Swift.String? = nil
        ) throws -> Swift.String {
            try Fleet.Application.Context.markdown(
                Self.given(name),
                repository: .init(owner: "rule-works", name: "kit"),
                reading: texts,
                asked: asked,
                command: "again"
            )
        }

        static func headings(_ markdown: Swift.String) -> [Swift.String] {
            markdown.split(separator: "\n").filter { $0.hasPrefix("## rule-codes-") }.map { Swift.String($0.dropFirst(3)) }
        }

        @Test(.tested) func `a file that holds a word of a part brings it, and one that does not names it`() throws {
            let without = try Self.printed("source", reading: ["let total = 1\n"])
            #expect(!Self.headings(without).contains("rule-codes-architecture/S1-S15"))
            #expect(without.contains("## Not printed\n"))
            #expect(without.contains("\n    again\n"))
            #expect(without.contains("\n- rule-codes-architecture/S1-S15: `.filter`, `.sorted`, "))
            let with = try Self.printed("source", reading: ["let open = all.filter { $0.isOpen }\n"])
            #expect(Self.headings(with).first == "rule-codes-architecture")
            #expect(Self.headings(with).contains("rule-codes-architecture/S1-S15"))
            #expect(!with.contains("## Not printed"))
            #expect(with.contains("Named above:\n\n- [N7]"))
        }

        @Test(.tested) func `a store test shows what is at home, and a statement brings its part`() throws {
            let without = try Self.printed("test")
            #expect(
                Self.headings(without) == [
                    "rule-codes-architecture", "rule-codes-sql", "rule-codes-architecture/E4-X14", "rule-codes-architecture/X5",
                    "rule-codes-architecture/X4", "rule-codes-architecture/Q3-G3",
                ]
            )
            #expect(without.contains("\n- rule-codes-sql/QF1-QF16: `.where`, "))
            #expect(without.contains("\n- rule-codes-sql/QP1-QL4: `write`, "))
            #expect(without.contains("Named above:\n\n- [S10]"))
            let with = try Self.printed("test", reading: ["rows.where { $0.id == 1 }\n"])
            #expect(Self.headings(with).contains("rule-codes-sql/QF1-QF16"))
            #expect(!Self.headings(with).contains("rule-codes-sql/QP1-QL4"))
        }

        @Test(.tested) func `a part is printed alone by its id, and an id no part has is refused`() throws {
            let one = try Self.printed("test", asked: "rule-codes-sql/QP1-QL4")
            #expect(Self.headings(one) == ["rule-codes-sql/QP1-QL4"])
            #expect(!one.contains("## Not"))
            #expect {
                try Self.printed("test", asked: "lint")
            } throws: { error in
                "\(error)".contains("--part lint is no part of the context; it is texts, rules or one of rule-codes-architecture, ")
            }
        }

        @Test(.tested) func `the files of the work are read, those of a stated folder too, and one not yet written is none`() throws {
            let fixture = try Self.checkout(manifests: Self.both)
            defer { try? fixture.root.delete.recursive() }
            try Fixture.write("let one = 1\n", to: "Sources/Kit/A.swift", in: fixture.checkout)
            try Fixture.write("not Swift\n", to: "Sources/Kit/Notes.md", in: fixture.checkout)
            let (place, work) = try Self.work(in: fixture, paths: ["Sources/Kit", "Sources/Kit/New.swift"])
            #expect(work.paths == ["Sources/Kit/-", "Sources/Kit/New.swift"])
            #expect(Fleet.Application.Context.written(work.paths, in: place) == ["let one = 1\n"])
            #expect(Fleet.Application.Context(paths: ["Sources/Kit"]).command(part: "<id>") == "rule codes context --part <id> 'Sources/Kit'")
        }

        static func place(folder: Swift.String?, manifests: Swift.Set<Swift.String>, paths: [Swift.String] = []) -> Place {
            Place(repository: .init(owner: "rule-codes", name: "kit"), top: "/kit", folder: folder, manifests: manifests, paths: paths)
        }

        @Test(.tested) func `a place knows its root, its packages and the package of a changed file`() {
            let top = Self.place(folder: "", manifests: ["", "Leaf", "Leaf/Deep", "Tests/Kit Tests/Fixtures"])
            #expect("\(top.root)" == "/kit")
            #expect(top.packages == [".", "Leaf", "Leaf/Deep"])
            #expect(top.inside("Sources/A.swift") == "Sources/A.swift")
            #expect(["A.swift", "Leaf/A.swift", "Leaf/Deep/A.swift", "Tests/Kit Tests/Fixtures/A.swift"].map(top.package(changed:)) == ["", "Leaf", "Leaf/Deep", ""])
            let leaf = Self.place(folder: "Leaf", manifests: ["", "Leaf", "Leaf/Deep"])
            #expect("\(leaf.root)" == "/kit/Leaf")
            #expect(leaf.inside("Leaf/Sources/A.swift") == "Sources/A.swift")
            #expect(["A.swift", "Deep/Sources/A.swift"].map(leaf.package(changed:)) == ["Leaf", "Leaf/Deep"])
            let none = Self.place(folder: nil, manifests: ["Leaf"])
            #expect("\(none.root)" == "/kit")
            #expect(none.inside("A.swift") == "A.swift")
            #expect(["A.swift", "Leaf/A.swift"].map(none.package(changed:)) == [nil, "Leaf"])
            #expect([nil, "", "Leaf"].map(Place.named) == ["no package", "the package at the top of the checkout", "the package in the folder Leaf"])
        }

        @Test(.tested) func `a folder that is stated is work in it, and a folder outside Git is refused`() throws {
            let fixture = try Self.checkout(manifests: Self.both)
            defer { try? fixture.root.delete.recursive() }
            #expect(try Self.work(in: fixture, paths: [".", "Sources/Kit"]).place.paths == ["-", "Sources/Kit/-"])
            #expect(try Self.work(in: fixture, paths: ["New/"]).place.paths == ["New/-"])
            #expect(try Self.work(in: fixture, paths: ["\(fixture.checkout)/Sources/New.swift"]).place.paths == ["Sources/New.swift"])
            let mixed = #expect(throws: Fleet.Error.self) { try Self.work(in: fixture, paths: ["Sources/Kit/A.swift", "Leaf/Package.swift"]) }
            #expect(mixed?.description == "Leaf/Package.swift is in the package in the folder Leaf and Sources/Kit/A.swift in the package at the top of the checkout; ask once for each package")
            let outside = #expect(throws: Fleet.Error.self) { try Self.work(in: fixture, paths: ["../elsewhere.swift"]) }
            #expect(outside?.description.hasPrefix("../elsewhere.swift is not in the Git checkout at ") == true)
            let bare = #expect(throws: Fleet.Error.self) { try Place(at: fixture.root.path) }
            #expect(bare?.description.hasPrefix("cannot read the Git checkout at ") == true)
            let none = #expect(throws: Fleet.Error.self) { try Place(at: "\(fixture.root.path)/none") }
            #expect(none?.description.hasPrefix("cannot resolve ") == true)
        }

        @Test(.tested) func `the line of the work names what was changed elsewhere, and says why the changes are not known`() throws {
            let fixture = try Self.checkout(manifests: Self.both)
            defer { try? fixture.root.delete.recursive() }
            for path in ["Leaf/Sources/Leaf/New.swift", "Sources/Kit/A.swift", "Sources/Kit/B.swift"] { try Fixture.write("let new = 1\n", to: path, in: fixture.checkout) }
            #expect(
                try Self.work(in: fixture).work.line
                    == "Work, read from the 2 Swift files that differ from where the branch left origin/main (others changed in the packages Leaf): target Kit; kind source."
            )
            #expect(try Self.work(in: fixture, paths: ["README.md"]).work.line == "Work, as stated: no target; every kind of file.")
            let kind = #expect(throws: Fleet.Error.self) { try Self.work(in: fixture, kinds: ["readme"]) }
            #expect(kind?.description == "--kind readme is no kind of file; it is one of manifest, source, test")
            try Fixture.run(["update-ref", "-d", "refs/remotes/origin/main"], at: fixture.checkout)
            #expect(try Self.work(in: fixture).work.line.hasPrefix("Work: nothing stated, and the changed files are not known ("))
            let place = try Place(at: fixture.checkout)
            #expect(try Fleet.Application.Context.Work(targets: [], kinds: [], place: place, among: []).line.hasSuffix("--kind manifest|source|test."))
        }

        @Test(.tested) func `what the manifest says of its leaf and of each target is stated`() {
            func stated(_ leaf: Fleet.Checkout.Leaf?, inferred: Swift.Bool = false, _ facts: [Fleet.Checkout.Target] = []) -> [Swift.String] {
                Fleet.Application.Context.stated(by: .init(repository: .init(owner: "a", name: "b"), leaf: leaf, inferred: inferred, facts: facts))
            }
            #expect(stated(nil).isEmpty)
            #expect(stated(.root, inferred: true) == ["The manifest says: leaf root, read from the folder's name; the package has no store."])
            #expect(
                stated(nil, [.init(name: "A Tests", own: ["b", "c"], reach: ["d"], tested: "A")]) == ["Target A Tests: own packages b, c; reach d; tests A."]
            )
        }

        @Test(.tested, .hang) func `no package in the checkout is said in both parts`() async throws {
            let fixture = try Self.checkout(manifests: ["Notes.md": "a note"])
            defer { try? fixture.root.delete.recursive() }
            let answer = try await Fleet.Application.Context(part: "rules").answer(at: fixture.checkout, asking: "")
            #expect(answer.text.contains("so no dependencies are stated. No folder of the checkout holds one.\n"))
            #expect(answer.text.hasSuffix("\(Fleet.Application.Context.checked)\n\nLint judges a package, and there is none here. The checkout holds none.\n"))
            #expect(!answer.text.contains(Fleet.Application.Context.unchecked))
        }

        @Test(.tested, .hang) func `a checkout without a commit has no rules to list`() async throws {
            let fixture = try Self.checkout(manifests: Self.both)
            defer { try? fixture.root.delete.recursive() }
            let empty = File.Path("\(fixture.root.path)/empty")
            try File.Directory(empty).create.recursive()
            try Fixture.run(["init", "--quiet"], at: empty)
            try Fixture.run(["remote", "add", "origin", "https://github.com/rule-codes/kit.git"], at: empty)
            try Fixture.write(Self.root, to: "Package.swift", in: empty)
            let answer = try await Fleet.Application.Context(kinds: ["source"], part: "rules").answer(at: empty, asking: "")
            #expect(answer.code == 1)
            #expect(answer.text.contains("The lint rules could not be listed: cannot read the Git checkout at "))
        }

        @Test(.tested) func `the rules whose check is wanted end the first group, with and without guidance`() {
            func composed(_ texts: Swift.Result<Swift.String, Fleet.Error>) -> Swift.String {
                Fleet.Application.Context.composed(
                    head: "head\n",
                    texts: texts,
                    waiting: ["## Rules whose check is wanted", "", "- wanted thing: A."],
                    rules: .success(.init(text: "none")),
                    bound: .max,
                    again: "again"
                ).text
            }
            let tail = "\n## Rules whose check is wanted\n\n- wanted thing: A.\n\n\(Fleet.Application.Context.checked)\n\nnone\n"
            #expect(composed(.success("texts\n")) == "head\n\n\(Fleet.Application.Context.unchecked)\n\ntexts\n" + tail)
            #expect(composed(.failure(.process("no answer"))) == "head\n\n\(Fleet.Application.Context.unchecked)\n\nno answer\n" + tail)
        }

        @Test(.tested) func `a rule list that fails is said, and the answer ends with 1`() {
            func composed(_ rules: Swift.Result<Fleet.Application.Context.Listing, Fleet.Error>?) -> (text: Swift.String, code: Swift.Int32) {
                Fleet.Application.Context.composed(head: "head\n", texts: nil, rules: rules, bound: 10, again: "again")
            }
            #expect(composed(nil) == ("head\n", 0))
            #expect(composed(.failure(.process("no list"))) == ("head\n\n\(Fleet.Application.Context.checked)\n\nThe lint rules could not be listed: no list\n", 1))
            #expect(composed(.success(.init(text: "none"))) == ("head\n\n\(Fleet.Application.Context.checked)\n\nnone\n", 0))
        }

        @Test(.tested) func `an answer without a release or facts says so, and one that sent all says that`() throws {
            let text = #"{"parts":[],"past":0}"#
            #expect(
                try Fleet.Application.Context.markdown(text, repository: .init(owner: "a", name: "b"))
                    == "Guidance of release unnamed for a/b.\nFacts that fit: none.\n\n## Not sent\n\nNone: every part that fits was sent.\n"
            )
        }
    }

    #if !os(Windows)
        extension Fleet.Application.Context.Test {
            static func served(_ curl: Swift.String) async throws -> (fixture: Fixture, scene: Scene) {
                let fixture = try Self.checkout(manifests: Self.both)
                let scene = Scene(root: "\(fixture.root.path)")
                try await scene.program("curl", "for last; do :; done; echo \"$last\" >> '\(scene.root)/asked'\n\(curl)")
                _ = try Self.stand(in: scene.root)
                return (fixture, scene)
            }

            static let facts = """
                case "$last" in
                */placement.json) echo '{"placement":[{"repository":"rule-codes/kit","class":"composition"}]}' ;;
                */packages.json) echo '{"entries":[]}' ;;
                */roles.json) echo '{"roles":[]}' ;;
                """

            @Test(.tested, .hang) func `the rules of the package are listed by its class, for the kinds of the work`() async throws {
                let (fixture, scene) = try await Self.served("\(Self.facts)\n*) exit 22 ;;\nesac")
                defer { try? fixture.root.delete.recursive() }
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("checkout")
                        let context = Fleet.Application.Context(kinds: ["source"], part: "rules")
                        let answer = try await context.answer(at: ".", asking: "") { setting in
                            { kinds, isBrief async throws(Fleet.Error) in
                                "\(setting.repository) \("\(setting.repository)@\(setting.revision)".count) \(kinds.map(\.rawValue)) \(isBrief)\na (error): A.\n"
                            }
                        }
                        #expect(answer.code == 0)
                        #expect(answer.text.hasSuffix("\n\nrule-codes/kit 55 [\"source\"] true\na (error): A.\n"), "\(answer.text)")
                        #expect(!answer.text.contains("were read, so rules of its class"))
                    }
                }
            }

            @Test(.tested, .hang) func `a list past the bound is counted, and printed whole when it is asked for alone`() async throws {
                let (fixture, scene) = try await Self.served("\(Self.facts.replacing("rule-codes/kit", with: "rule-codes/other"))\n*) cat \"$(dirname \"$0\")/../guidance.json\" ;;\nesac")
                defer { try? fixture.root.delete.recursive() }
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("checkout")
                        func answer(_ part: Swift.String) async throws -> Swift.String {
                            try await Fleet.Application.Context(part: part).answer(at: ".", asking: "https://texts") { _ in
                                { _, _ async throws(Fleet.Error) in "\na (error): A.\n" + Swift.String(repeating: "b", count: Fleet.Application.Context.bound) + "\n" }
                            }.text
                        }
                        let both = try await answer("")
                        #expect(both.contains("Targets: Kit, Kit Tests.\n"))
                        #expect(both.contains("## rule-codes-sql\n"))
                        #expect(both.contains("Not printed: "))
                        let alone = try await answer("rules")
                        #expect(alone.contains("\na (error): A.\nbbb"))
                        #expect(alone.contains("rule-codes/kit is not in rule.codes' public inventory"))
                    }
                }
            }

            @Test(.tested, .hang) func `when the facts of rule.codes are not read the rules are listed all the same, and it is said`() async throws {
                let (fixture, scene) = try await Self.served("echo 'curl: (22) returned error: 404' >&2; exit 22")
                defer { try? fixture.root.delete.recursive() }
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("checkout")
                        let answer = try await Fleet.Application.Context(part: "rules").answer(at: ".", asking: "") { _ in
                            { _, _ async throws(Fleet.Error) in "a (error): A.\n" }
                        }
                        #expect(answer.code == 0)
                        #expect(answer.text.contains("\nNot all of rule.codes' facts about rule-codes/kit were read, so rules of its class may be missing: "))
                        #expect(answer.text.contains("\na (error): A.\n"))
                        #expect(!answer.text.contains("public inventory"))
                    }
                }
            }

            @Test(.tested, .hang) func `the command prints the texts of the address in the environment, and says when the rules cannot be listed`() async throws {
                let (fixture, scene) = try await Self.served("case \"$last\" in https:*) echo 'curl: (22) returned error: 404' >&2; exit 22 ;; *) cat \"$(dirname \"$0\")/../guidance.json\" ;; esac")
                defer { try? fixture.root.delete.recursive() }
                let result = await #expect(processExitsWith: .exitCode(1), observing: [\.standardOutputContent]) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("checkout")
                        try Environment.write("RULE_GUIDANCE", to: "file://\(scene.root)/guidance.json")
                        try Environment.write("XDG_CACHE_HOME", to: "\(scene.root)/guidance.json")
                        var context = Fleet.Application.Context(kinds: ["source"])
                        try await context.run()
                    }
                }
                let out = Swift.String(decoding: try #require(result).standardOutputContent, as: UTF8.self)
                #expect(out.hasPrefix("Context of rule-codes/kit, the package at the top of the checkout.\nWork, as stated: no target; kind source.\n"))
                #expect(out.contains("## rule-codes-sql\n"))
                #expect(out.contains("The lint rules could not be listed: "))
                #expect(try scene.text("asked").contains("\(Fleet.Inventory.location)\n"))
            }

            @Test(.tested, .hang) func `curl that says nothing is named by how it ended, and no curl at all is said`() async throws {
                let scene = try Scene()
                defer { scene.remove() }
                try await scene.program("curl", "echo \"$7\" >> '\(scene.root)/asked'; [ -e '\(scene.root)/said' ] && echo 'curl: (7) nobody is there' >&2; exit 7")
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter()
                        let checkout = Fleet.Checkout(repository: .init(owner: "a", name: "b"))
                        func said() -> Swift.String {
                            do throws(Fleet.Error) { return try Fleet.Application.Context.asked("https://c/d?e=f", checkout: checkout) } catch { return "\(error)" }
                        }
                        #expect(said().hasPrefix("no guidance was received: https://c/d?e=f did not answer: "))
                        #expect(try scene.text("asked") == "https://c/d?e=f&\(checkout.query)\n")
                        try scene.write("", at: "said")
                        #expect(said() == "no guidance was received: https://c/d?e=f did not answer: (7) nobody is there")
                        try Environment.write("PATH", to: "\(scene.root)/none")
                        #expect(said().hasPrefix("no guidance was received: cannot run curl to ask https://c/d?e=f: "))
                    }
                }
            }

            @Test(.tested, .hang) func `an address that refuses the facts is asked again without them, and the address in the program is the default`() async throws {
                let (fixture, scene) = try await Self.served("case \"$last\" in *leaf=*) exit 22 ;; *) cat \"$(dirname \"$0\")/../guidance.json\" ;; esac")
                defer { try? fixture.root.delete.recursive() }
                let result = await #expect(processExitsWith: .exitCode(0), observing: [\.standardOutputContent]) { [scene = scene as Scene] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try scene.enter("checkout")
                        try Environment.write("RULE_GUIDANCE", to: "")
                        var context = Fleet.Application.Context(kinds: ["source"], part: "texts")
                        try await context.run()
                    }
                }
                #expect(Swift.String(decoding: try #require(result).standardOutputContent, as: UTF8.self).contains("## rule-codes-sql\n"))
                let asked = try scene.text("asked").split(separator: "\n")
                #expect(asked.count == 2)
                #expect(asked.allSatisfy { $0.hasPrefix("\(Fleet.Application.Context.location)?repository=rule-codes/kit") })
            }
        }
    #endif
#endif
