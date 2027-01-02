#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Fleet_Compare
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Lower.Test {
        @Suite(.instance, .hang) struct `Compare Test` {
            typealias Lower = Fleet.Application.Lint.Lower
            typealias Fixture = Fleet.Application.Lint.Comparison.Fixture

            static let head = "a69ba08e8cd276f2b8f7c8f0eb879b8e82dcb2ac"

            static func match(
                _ name: Swift.String,
                in repository: Swift.String,
                declaration: Swift.String = "func reversedLabels() -> [String]",
                kind: Swift.String = "method",
                head: Swift.String = head
            ) -> Swift.String {
                #"{"repository":"rule-codes/\#(repository)","module":"\#(repository.uppercased())","kind":"\#(kind)","name":"\#(name)","declaration":"\#(declaration)","depth":1,"head":"\#(head)"}"#
            }

            static func resolved(_ pins: [(Swift.String, Swift.String)]) -> Swift.String {
                let pins = pins.map { #"{"location":"https://github.com/rule-codes/\#($0.0)","state":{"revision":"\#($0.1)"}}"# }
                return #"{"pins":[\#(pins.joined(separator: ","))]}"#
            }

            static func measure(
                _ fixture: Fixture,
                matches: [Swift.String],
                left: Swift.Int = 0,
                interface: Swift.String? = nil
            ) async -> Lower {
                await Lower.measure(at: fixture.checkout, git: Git.Client()) { location throws(Fleet.Error) in
                    if location.hasSuffix("/interface.json") {
                        guard let interface else { throw .unmeasured("no interface") }
                        return interface
                    }
                    return #"{"matches":[\#(matches.joined(separator: ","))],"left":\#(left)}"#
                }
            }

            @Test
            func `without Package.resolved nothing is compared, and a line says so`() async throws {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                defer { try? fixture.root.delete.recursive() }
                let lower = await Self.measure(fixture, matches: [])
                #expect(lower.notes.isEmpty)
                #expect(lower.said.count == 1)
                #expect(lower.said.first?.contains("nothing was compared: UNMEASURED: there is no Package.resolved") == true)
            }

            @Test
            func `an answer that census cut is said, and a match with no candidate gives no note`() async throws {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write(Self.resolved([("a", Self.head)]), to: "Package.resolved", in: fixture.checkout)
                let lower = await Self.measure(fixture, matches: [], left: 2)
                #expect(lower.notes.isEmpty)
                #expect(lower.said == ["rule codes lint: compare with lower packages: census cut 2 matches of reversed labels, so reversedLabels(of:) may miss some"])
            }

            @Test
            func `a function whose body stood in the package before is not new, nor is a short one`() async throws {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.run(["update-ref", "refs/remotes/origin/main", "HEAD"], at: fixture.checkout)
                try Fixture.run(["mv", "Sources/A/Added.swift", "Sources/A/Moved.swift"], at: fixture.checkout)
                try Fixture.write("func shortNamed(of name: String) -> String { name }\n", to: "Sources/A/Short.swift", in: fixture.checkout)
                try Fixture.write(Fleet.Application.Lint.Lower.Test.added.replacing("reversedLabels", with: "testedLabels"), to: "Tested.swift", in: fixture.checkout)
                #expect(try Lower.added(at: fixture.checkout, git: Git.Client()).isEmpty)
                try Fixture.write(Fleet.Application.Lint.Lower.Test.added.replacing("reversedLabels", with: "otherLabels"), to: "Sources/A/Other.swift", in: fixture.checkout)
                #expect(try Lower.added(at: fixture.checkout, git: Git.Client()).map { "\($0.file)" } == ["Sources/A/Other.swift"])
            }

            @Test
            func `census's interface that is older than the commit taken gives no note, and a line names the packages`() async throws {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                defer { try? fixture.root.delete.recursive() }
                let git = Git.Client()
                var heads: [Swift.String: (old: Swift.String, new: Swift.String)] = [:]
                for name in ["a", "b"] {
                    let checkout = File.Path("\(fixture.checkout)/.build/checkouts/\(name)")
                    try git.initialize(at: checkout, worktree: .created)
                    try Fixture.run(["commit", "--quiet", "--allow-empty", "--message", "old"], at: checkout)
                    let old = "\(try git.head(at: checkout))"
                    try Fixture.run(["commit", "--quiet", "--allow-empty", "--message", "new"], at: checkout)
                    heads[name] = (old, "\(try git.head(at: checkout))")
                }
                let (a, b) = (try #require(heads["a"]), try #require(heads["b"]))
                try Fixture.write(Self.resolved([("a", a.new), ("b", b.new)]), to: "Package.resolved", in: fixture.checkout)
                try Fixture.write(".build\nPackage.resolved\n", to: ".gitignore", in: fixture.checkout)
                let one = [Self.match("One.reversedLabels()", in: "a", head: a.old), Self.match("Two.reversedLabels()", in: "a", head: a.old)]
                let stale = await Self.measure(fixture, matches: one)
                #expect(stale.notes.isEmpty)
                #expect(stale.said == ["rule codes lint: compare with lower packages: census's interface is older than the commit taken of rule-codes/a, so it gives no note"])
                let both = await Self.measure(fixture, matches: one + [Self.match("B.reversedLabels()", in: "b", head: b.old)])
                #expect(both.said.first?.hasSuffix("of rule-codes/a, rule-codes/b, so they give no note") == true)

                let pin = Fleet.Compare.Pins.Pin(checkout: "a", revision: try #require(Git.Object.ID(rawValue: a.old)))
                #expect(!Lower.isOlder(Git.Object.ID(rawValue: a.new), than: pin, in: fixture.checkout, git: git))
                #expect(!Lower.isOlder(Git.Object.ID(rawValue: Self.head), than: pin, in: fixture.checkout, git: git))
                #expect(!Lower.isOlder(nil, than: pin, in: fixture.checkout, git: git))
                let gone = Fleet.Compare.Pins.Pin(checkout: "gone", revision: pin.revision)
                #expect(!Lower.isOlder(Git.Object.ID(rawValue: a.new), than: gone, in: fixture.checkout, git: git))
            }

            @Test
            func `the nearest candidate comes first, with its place in the checkout, and at most ten are named`() async throws {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                defer { try? fixture.root.delete.recursive() }
                let more = ["Alpha", "Beta", "Gamma", "Delta"].map { Fleet.Application.Lint.Lower.Test.added.replacing("reversedLabels", with: "reversedLabels\($0)") }.joined(separator: "\n")
                let near = """
                    func reversedParts(of name: Lens) -> Lens {
                        let one: Lens = Lens(name)
                        let two = one
                        let three = two
                        return three
                    }
                    """
                try Fixture.write(more, to: "Sources/A/More.swift", in: fixture.checkout)
                try Fixture.write(near, to: "Sources/A/Near.swift", in: fixture.checkout)
                try Fixture.write(Self.resolved([("a", Self.head), ("b", Self.head)]), to: "Package.resolved", in: fixture.checkout)
                let sources = File.Path("\(fixture.checkout)/.build/checkouts/a/Sources/A")
                try File.Directory(sources).create.recursive()
                try Fixture.write("extension Name { func reversedParts(by step: Int) -> Int { 1 } }\n", to: "0.swift", in: sources)
                try Fixture.write("extension Other { func reversedParts() -> Int { 1 } }\n", to: "1.swift", in: sources)
                try Fixture.write("reversedParts\n", to: "2.txt", in: sources)
                try Fixture.write("// none\n", to: "3.swift", in: sources)
                try Fixture.write("\nextension Name { func reversedParts() -> Int { 1 } }\n", to: "4.swift", in: sources)
                let matches =
                    ["One", "Two", "Three"].map { Self.match("\($0).reversedLabels()", in: "a", declaration: "func reversedLabels() -> Int") }
                    + ["One", "Two", "Three"].map { Self.match("\($0).reversedLabelsAlphaBetaGammaDelta()", in: "a", declaration: "func x() -> Int") }
                    + [
                        Self.match("Name.reversedParts()", in: "a", declaration: "func reversedParts() -> Int"),
                        Self.match("Name.reversedParts()", in: "b", declaration: "func reversedParts() -> Int"),
                    ]
                let interface = #"{"symbols":[{"kind":"struct","name":"Lens"}]}"#
                let lower = await Self.measure(fixture, matches: matches, interface: interface)
                #expect(lower.said.isEmpty)
                #expect(lower.notes.count == 10)
                #expect(
                    lower.notes.first == "Sources/A/Near.swift:1:1: note: [compare with] reversedParts(of:): compare with Name.reversedParts() in rule-codes/a "
                        + "(a/Sources/A/4.swift:2): `func reversedParts() -> Int`. Would one call to it leave nothing of this body?"
                )
                #expect(lower.notes.dropFirst().first?.contains("in rule-codes/b (module B)") == true)
                #expect(lower.notes.dropFirst(2).first?.contains("compare with One.reversedLabels() in rule-codes/a (module A)") == true)
            }

            @Test
            func `a package whose interface cannot be read keeps its candidates, by the result they give`() async throws {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write(Self.resolved([("a", Self.head)]), to: "Package.resolved", in: fixture.checkout)
                let matches = [Self.match("A.reversedLabels()", in: "a", declaration: "func reversedLabels() -> Int"), Self.match("B.reversedLabels()", in: "a")]
                let lower = await Self.measure(fixture, matches: matches)
                #expect(lower.said.isEmpty)
                #expect(lower.notes.count == 2)
                #expect(lower.notes.first?.contains("compare with B.reversedLabels()") == true)
            }

            @Test
            func `census that gives no text is unmeasured, and a file that is read is its answer`() async throws {
                let stage = try Fleet.Application.Stage()
                let root = stage.root
                try stage.tool("curl", #"case "$*" in *good*) echo answer;; *) echo 'curl: (22) 404' >&2; exit 22;; esac"#)
                await #expect(processExitsWith: .success) { [root = root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        #expect(try await Lower.read("https://rule.codes/good").contains("answer"))
                        let error = await #expect(throws: Fleet.Error.self) { _ = try await Lower.read("https://rule.codes/bad") }
                        #expect(error.map { "\($0)".hasPrefix("UNMEASURED: census did not answer: ") } == true)
                    }
                }
            }
        }
    }
#endif
