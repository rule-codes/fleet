#if Command
    import Git
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Sweep.List Tests` {
        typealias Node = Fleet.Composition.Plan.Node

        static func commit(_ digit: Swift.String) -> Swift.String { Swift.String(repeating: digit, count: 40) }

        static func list(base: Swift.String = commit("b"), syntax: Swift.String = commit("5")) throws -> Sweep::Sweep.List {
            try .init(
                parsing: """
                    [{"name":"unrelated","sha":"\(commit("d"))","role":"row"},
                     {"name":"swiftlang/swift-syntax","sha":"\(syntax)","role":"package","version":"604.0.0"},
                     {"name":"app","sha":"\(commit("a"))","role":"row","version":"0.1.0"},
                     {"name":"rule-forks/base","sha":"\(base)","role":"outside"}]
                    """
            )
        }

        static func graph(base: Swift.String = "b") -> [Swift.String: Node] {
            [
                "app": .init(name: "app", kind: nil, files: 1, dependencies: ["base"], content: "a", outside: ["swiftlang/swift-syntax"]),
                "base": .init(name: "base", kind: nil, files: 1, dependencies: [], content: base),
                "unrelated": .init(name: "unrelated", kind: nil, files: 1, dependencies: [], content: "d"),
            ]
        }

        static func key(of name: Swift.String, base: Swift.String = "b", on list: Sweep::Sweep.List) throws -> Swift.String {
            let subject = try #require(Fleet.Sweep.Subject(name, in: graph(base: base)))
            return list.key(of: subject, compiler: "swift 6.4.4", machine: "image", check: "validate:1")
        }

        @Test func `one list has one digest, whatever the order it was written in, and another commit gives another`() throws {
            let list = try Self.list()
            #expect(try Sweep::Sweep.List(parsing: list.text) == list)
            #expect(try Sweep::Sweep.List(list.entries.reversed()).digest == list.digest)
            #expect(Sweep::Sweep.List.file(list.digest) == "lists/\(list.digest.hex).json")
            let sha = try #require(Git.Object.ID(rawValue: Self.commit("c")))
            #expect(try list.replacing("rule-forks/base", with: sha) == Self.list(base: Self.commit("c")))
            #expect(try list.replacing("rule-forks/base", with: sha).digest != list.digest)
            #expect(throws: Fleet.Error.self) { try list.replacing("absent", with: sha) }
        }

        @Test func `a list says which repositories are tested, whose they are and which versions it holds`() throws {
            let list = try Self.list()
            #expect(list.rows == ["app", "unrelated"])
            #expect(list.repositories.map(\.slug.description) == ["rule-codes/app", "rule-forks/base", "rule-codes/unrelated"])
            #expect(list.versions == ["swiftlang/swift-syntax": Self.commit("5")])
            let pin = try JSON.parse(list.resolved)["pins"][0]
            #expect(Swift.String(pin["identity"]) == "swift-syntax")
            #expect(Swift.String(pin["state"]["version"]) == "604.0.0")
        }

        @Test(arguments: [
            "[]", "{", #"[{"name":"app","sha":"main","role":"row"}]"#, #"[{"name":"app","sha":"\#(commit("a"))","role":"else"}]"#,
            #"[{"name":"app","sha":"\#(commit("a"))","role":"row","version":"main"}]"#, #"[{"name":"x","sha":"\#(commit("a"))","role":"package"}]"#,
            #"[{"name":"app","sha":"\#(commit("a"))","role":"row"},{"name":"rule-forks/app","sha":"\#(commit("b"))","role":"row"}]"#,
            #"[{"name":"a/../b","sha":"\#(commit("a"))","role":"row"}]"#,
        ])
        func `a list that names no commit, no role, or one name twice is refused`(text: Swift.String) {
            #expect(throws: Fleet.Error.self) { try Sweep::Sweep.List(parsing: text) }
        }

        @Test func `a digest that is none is no file's name`() {
            for text in ["", "main", "../state/linux", Swift.String(repeating: "A", count: 64)] {
                #expect(throws: Fleet.Error.self) { try Sweep::Sweep.List.digest(text) }
            }
        }

        @Test func `another commit of one package changes its key and the key of what stands on it, and no other`() throws {
            let list = try Self.list()
            let next = try Self.list(base: Self.commit("c"))
            #expect(try Self.key(of: "base", on: list) != Self.key(of: "base", base: "c", on: next))
            #expect(try Self.key(of: "app", on: list) != Self.key(of: "app", base: "c", on: next))
            #expect(try Self.key(of: "unrelated", on: list) == Self.key(of: "unrelated", base: "c", on: next))
        }

        @Test func `another version from outside changes only the key of what may take it`() throws {
            let list = try Self.list()
            let next = try Self.list(syntax: Self.commit("6"))
            #expect(try Self.key(of: "app", on: list) != Self.key(of: "app", on: next))
            #expect(try Self.key(of: "base", on: list) == Self.key(of: "base", on: next))
        }

        @Test func `a line measured at another commit or version than the list's is notrun with the reason`() throws {
            let list = try Self.list()
            func held(sha: Swift.String = Self.commit("a"), outside: Swift.String) throws -> JSON {
                list.held(try JSON.parse(#"{"name":"app","sha":"\#(sha)","state":"green","detail":"fine","measurement":{"outside":"\#(outside)"}}"#))
            }
            #expect(Swift.String(try held(outside: "swiftlang/swift-syntax@\(Self.commit("5"))")["state"]) == "green")
            #expect(Swift.String(try held(outside: "swiftlang/swift-syntax@unresolved")["state"]) == "green")
            #expect(
                Swift.String(try held(outside: "swiftlang/swift-syntax@\(Self.commit("6"))")["detail"])
                    == "not measured on the list: swiftlang/swift-syntax resolved to 6666666, not to the list's 5555555"
            )
            #expect(Swift.String(try held(outside: "apple/swift-nio@\(Self.commit("5"))")["state"]) == "notrun")
            #expect(Swift.String(try held(sha: Self.commit("c"), outside: "")["state"]) == "notrun")
        }

        @Test func `a kept line comes back at the asked commit with its run, and only the newest few of a repository stay`() throws {
            let line = try JSON.parse(#"{"name":"app","sha":"\#(Self.commit("a"))","state":"green","detail":"fine","key":"old"}"#)
            var kept = Sweep::Sweep.List.Kept()
            let app = Fleet.Repository.Slug(owner: "rule-codes", name: "app")
            for number in 0..<9 {
                kept.keep([.init(key: "\(number)", repository: app, origin: .init(run: "run/\(number)", at: "then"), line: line)])
            }
            #expect(kept.line("0", of: app) == nil)
            #expect(kept.line("8", of: .init(owner: "rule-codes", name: "other")) == nil)
            let lines = try kept.text.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
            let found = try #require(try Sweep::Sweep.List.Kept(lines: lines).line("8", of: app))
            let reused = found.reused(at: try #require(Git.Object.ID(rawValue: Self.commit("c"))), count: "new")
            #expect(Swift.String(reused["sha"]) == Self.commit("c"))
            #expect(Swift.String(reused["key"]) == "new")
            #expect(Swift.String(reused["detail"]) == "fine (reused from run/8 of then: nothing it was measured on has changed)")
        }

        @Test func `the digest of a file's name is read back, a package without a version pins its commit alone`() throws {
            let list = try Self.list()
            #expect(try Sweep::Sweep.List.digest(list.digest.hex) == list.digest)
            let bare = try Sweep::Sweep.List(parsing: "[{\"name\":\"X/Y\",\"sha\":\"\(Self.commit("5"))\",\"role\":\"package\"}]")
            #expect(bare.versions == ["x/y": Self.commit("5")])
            #expect(
                bare.resolved
                    == "{\"pins\":[{\"identity\":\"y\",\"kind\":\"remoteSourceControl\",\"location\":\"https://github.com/X/Y\",\"state\":{\"revision\":\"\(Self.commit("5"))\"}}],\"version\":3}\n"
            )
        }

        @Test func `a line departs from the list by its repository, its commit or the first package by name`() throws {
            let list = try Self.list()
            let sha = try #require(Git.Object.ID(rawValue: Self.commit("c")))
            #expect(list.departure(name: "gone", sha: nil, outside: "") == "the list does not hold gone")
            #expect(list.departure(name: "app", sha: nil, outside: "") == nil)
            #expect(list.departure(name: "app", sha: sha, outside: "") == "app was measured at ccccccc, not at the list's aaaaaaa")
            let outside = "z/z@\(Self.commit("1")) a/a@\(Self.commit("1")) swiftlang/swift-syntax@\(Self.commit("5"))"
            #expect(list.departure(name: "app", sha: nil, outside: outside) == "the list holds no version of a/a")
        }

        @Test func `a kept line without a repository is refused, and a key stands for one repository`() throws {
            #expect(throws: Fleet.Error.self) { try Sweep::Sweep.List.Kept(lines: [.object([("key", .string("k"))])]) }
            let line = try JSON.parse(#"{"name":"app","key":"old","detail":"fine"}"#)
            let slugs = [Fleet.Repository.Slug(owner: "o", name: "a"), Fleet.Repository.Slug(owner: "o", name: "b")]
            var kept = Sweep::Sweep.List.Kept(slugs.map { .init(key: "k", repository: $0, line: line) })
            kept.keep([.init(key: "k", repository: slugs[0], origin: .init(run: "r", at: "t"), line: .null)])
            #expect(kept.lines.map(\.repository) == [slugs[1], slugs[0]])
            #expect(kept.line("k", of: slugs[0])?.origin.run == "r")
            let sha = try #require(Git.Object.ID(rawValue: Self.commit("c")))
            #expect(kept.line("k", of: slugs[0])?.reused(at: sha).serialize() == "{}")
            #expect(kept.line("k", of: slugs[1]).map { Swift.String($0.reused(at: sha)["key"]) } == "old")
        }

        @Test func `two lists of one change compare each dependent on each platform`() throws {
            let before = try Self.list()
            let after = try Self.list(base: Self.commit("c"))
            let sha = try #require(Git.Object.ID(rawValue: Self.commit("a")))
            let green = Sweep.Result(name: "app", owner: "rule-codes", sha: sha, state: .green, detail: "its tests pass", part: "p")
            let other = Sweep.Result(name: "app", owner: "else", sha: sha, state: .red, detail: "no", part: "p")
            let red = Sweep.Result(name: "app", owner: "rule-codes", sha: sha, state: .red, detail: "it breaks", part: "p")
            let compared = try Fleet.Sweep.Batch(from: before, to: after).judged(from: before, on: ["linux", "macos"]) { digest throws(Fleet.Error) in
                digest == before.digest ? ["linux": [red, green, other]] : ["linux": [red]]
            }.comparisons
            #expect(compared.map(\.name) == ["base"])
            #expect(compared.first?.owner == "rule-forks")
            #expect(compared.first?.before.description == Self.commit("b"))
            #expect(compared.first?.after.description == Self.commit("c"))
            #expect(compared.first?.dependents.map(\.name) == ["app", "unrelated"])
            #expect(compared.first?.dependents.map(\.reason) == ["linux: not proven before the change (green): its tests pass", "linux: no result after the change"])
        }

        @Test func `lists of no change, of other repositories or of other rows are not compared`() throws {
            let list = try Self.list()
            #expect(throws: Fleet.Error.self) { try list.changes(to: list) }
            #expect(throws: Fleet.Error.self) { try list.changes(to: .init(list.entries.filter { $0.name != "rule-forks/base" })) }
            #expect(throws: Fleet.Error.self) { try list.changes(to: .init(list.entries.map { .init(name: $0.name, commit: $0.commit, role: $0.role == .row ? .outside : $0.role) })) }
            #expect(throws: Fleet.Error.self) {
                try list.changes(to: .init(list.entries.map { .init(name: $0.name == "rule-forks/base" ? "rule-forks/bass" : $0.name, commit: $0.commit, role: $0.role, version: $0.version) }))
            }
        }
    }
#endif
