#if Command
    import Command
    import Git
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    extension Fleet.Application.Tag {
        @Suite(.instance) struct Test {
            static let either = "1111111111111111111111111111111111111111"
            static let pair = "2222222222222222222222222222222222222222"
            static let json = "3333333333333333333333333333333333333333"
            static let testing = "4444444444444444444444444444444444444444"

            static let first = Version.Semantic(major: 0, minor: 1, patch: 0)
            static let repair = Version.Semantic(major: 0, minor: 1, patch: 1)

            static let snapshot: [Fleet.Application.Tag.Pin] = [
                .init(name: "either", sha: either, version: first),
                .init(name: "pair", sha: pair, version: first),
                .init(name: "json", sha: json, version: first),
                .init(name: "testing", sha: testing, role: .outside),
            ]

            static let takes: [Swift.String: Swift.Set<Swift.String>] = [
                "either": [],
                "pair": ["either"],
                "json": ["pair", "testing"],
                "testing": [],
            ]

            static func results(_ states: [Swift.String: Fleet.Composition.Result.State] = [:]) -> [Fleet.Composition.Result] {
                snapshot.map {
                    .init(
                        name: .init(_unchecked: $0.name),
                        sha: Git.Object.ID(rawValue: $0.sha),
                        platform: "linux",
                        state: states[$0.name] ?? .green,
                        detail: "its detail"
                    )
                }
            }

            static func readiness(
                pair: Swift.String = #"{"repository":"rule-codes/pair","head":"2222222222222222222222222222222222222222","ready":true,"missing":[]}"#
            )
                throws -> Fleet.Application.Tag.Readiness
            {
                try .init(
                    #"{"ready":[{"repository":"rule-codes/either","head":"1111111111111111111111111111111111111111","ready":true,"missing":[]},"#
                        + #"{"repository":"rule-codes/json","head":"3333333333333333333333333333333333333333","ready":true,"missing":[]},"#
                        + pair + "]}"
                )
            }

            static func table(
                snapshot: [Fleet.Application.Tag.Pin] = snapshot,
                takes: [Swift.String: Swift.Set<Swift.String>] = takes,
                results: [Fleet.Composition.Result] = results(),
                readiness: Fleet.Application.Tag.Readiness,
                manifests: [Swift.String: [Swift.String]] = [:]
            ) -> Fleet.Application.Tag.Table {
                .init(
                    snapshot: snapshot,
                    takes: takes,
                    reasons: Fleet.Application.Tag.Table.reasons(of: snapshot, results: results, readiness: readiness, manifests: manifests)
                )
            }

            @Test
            func `the closed rows that are ready may be tagged while an open row of the same set is not`() throws {
                let table = Self.table(readiness: try Self.readiness())
                #expect(table.rows.filter(\.may).map(\.pin.name) == ["either", "pair"])
                #expect(table.rows.filter(\.may).map(\.pin.sha) == [Self.either, Self.pair])
                #expect(
                    table.lines == [
                        "either \(Self.either) closed, may be tagged 0.1.0",
                        "json \(Self.json) open, may not be tagged 0.1.0: it takes testing, not released and not closed",
                        "pair \(Self.pair) closed, may be tagged 0.1.0",
                        "testing \(Self.testing) was never released and is not in the set",
                        "2 of 3 rows are closed; 2 may be tagged; 1 more were never released and are not in the set",
                    ]
                )
            }

            @Test
            func `an untagged dependency two levels down keeps a row open, and the table names each repository between them`() throws {
                let snapshot: [Fleet.Application.Tag.Pin] = [
                    .init(name: "either", sha: Self.either, version: Self.first),
                    .init(name: "json", sha: Self.json, version: Self.first),
                    .init(name: "pair", sha: Self.pair, role: .outside),
                    .init(name: "testing", sha: Self.testing, role: .outside),
                ]
                let takes: [Swift.String: Swift.Set<Swift.String>] = ["either": [], "json": ["pair"], "pair": ["either", "testing"], "testing": []]
                let closure = Fleet.Application.Tag.Closure(snapshot: snapshot, takes: takes)
                #expect(closure.closed == ["either"])
                #expect(closure.reach(of: "json") == ["pair", "either", "testing"])
                #expect(closure.open(of: "json") == ["pair", "testing"])
                let table = Fleet.Application.Tag.Table(snapshot: snapshot, takes: takes, reasons: [:])
                #expect(table.rows.filter(\.may).map(\.pin.name) == ["either"])
                #expect(table.rows[1].line == "json \(Self.json) open, may not be tagged 0.1.0: it takes pair, testing, not released and not closed")

                var released = snapshot
                released[3].role = .released
                released[3].version = Self.first
                let half = Fleet.Application.Tag.Closure(snapshot: released, takes: takes)
                #expect(half.open(of: "json") == ["pair"])
                released[2].role = .released
                released[2].version = Self.first
                let whole = Fleet.Application.Tag.Table(snapshot: released, takes: takes, reasons: [:])
                #expect(whole.rows.filter(\.may).map(\.pin.name) == ["either", "json"])
                #expect(whole.rows[2].line == "pair \(Self.pair) has the tag 0.1.0")
                #expect(whole.summary == "2 of 2 rows are closed; 2 may be tagged; 2 more have the tag already")
            }

            @Test
            func `a row that may not be tagged stops the rows that take it and no other row`() throws {
                let snapshot = Self.snapshot.map { Fleet.Application.Tag.Pin(name: $0.name, sha: $0.sha, role: $0.name == "testing" ? .released : .row, version: Self.first) }
                let red = Self.table(
                    snapshot: snapshot,
                    readiness: try Self.readiness(
                        pair: #"{"repository":"rule-codes/pair","head":"2222222222222222222222222222222222222222","ready":false,"missing":["allocations: red"]}"#
                    )
                )
                #expect(red.rows.filter(\.may).map(\.pin.name) == ["either"])
                #expect(red.rows.map(\.closed) == [true, true, true, false])
                #expect(red.rows[2].line == "pair \(Self.pair) closed, may not be tagged 0.1.0: census: allocations: red")
                #expect(red.rows[1].line == "json \(Self.json) closed, may not be tagged 0.1.0: it takes pair, not to be tagged in this run")
                #expect(red.summary == "3 of 3 rows are closed; 1 may be tagged; 1 more have the tag already")

                let moved = Self.table(
                    snapshot: snapshot,
                    readiness: try Self.readiness(
                        pair: #"{"repository":"rule-codes/pair","head":"5555555555555555555555555555555555555555","ready":true,"missing":[]}"#
                    )
                )
                #expect(moved.rows[2].reasons == ["census: it read 5555555, not this commit"])

                let unread = Self.table(
                    snapshot: snapshot,
                    readiness: try Self.readiness(pair: #"{"repository":"rule-codes/pair","head":null,"ready":false,"missing":["no head read"]}"#)
                )
                #expect(unread.rows[2].reasons == ["census: no head read"])

                let failed = Self.table(snapshot: snapshot, results: Self.results(["json": .red]), readiness: try Self.readiness())
                #expect(failed.rows.filter(\.may).map(\.pin.name) == ["either", "pair"])
                #expect(failed.rows[1].reasons == ["the composition: red: its detail"])

                let manifest = Self.table(snapshot: snapshot, readiness: try Self.readiness(), manifests: ["either": ["its manifest names byte by branch"]])
                #expect(manifest.rows.filter(\.may).map(\.pin.name) == [])
                #expect(manifest.rows[0].reasons == ["its manifest names byte by branch"])
                #expect(manifest.rows[2].waits == ["either"])
                #expect(manifest.rows[1].waits == ["either", "pair"])
            }

            @Test
            func `two rows that take each other are open, and a failing dependency that has the tag is named on its own line`() throws {
                let snapshot: [Fleet.Application.Tag.Pin] = [
                    .init(name: "either", sha: Self.either),
                    .init(name: "pair", sha: Self.pair),
                    .init(name: "testing", sha: Self.testing, role: .released, version: Self.first),
                ]
                let table = Fleet.Application.Tag.Table(
                    snapshot: snapshot,
                    takes: ["either": ["pair", "testing"], "pair": ["either"], "testing": []],
                    reasons: ["testing": ["the composition: notbuilt: its detail"]]
                )
                #expect(table.rows.filter(\.may).map(\.pin.name) == [])
                #expect(table.rows[0].open == ["pair"])
                #expect(table.rows[1].open == ["either"])
                #expect(table.rows[2].line == "testing \(Self.testing) has the tag 0.1.0, and it fails: the composition: notbuilt: its detail")
            }

            @Test
            func `the manifest of a tagged commit names the version for every rule-codes dependency and leaves the rest as it is`() throws {
                let main = """
                    let package = Package(
                        name: "pair",
                        dependencies: [
                            .package(url: "https://github.com/rule-codes/either", branch: "main"),
                            .package(url: "https://github.com/rule-codes/text.git", branch: "main", traits: ["Byte"]),
                            .package(
                                url: "https://github.com/rule-codes/standard-library-extensions",
                                branch: "main"
                            ),
                            .package(url: "https://github.com/swiftlang/swift-syntax.git", "604.0.0"..<"605.0.0"),
                            .package(url: "https://github.com/apple/swift-log", branch: "main"),
                            .package(url: "https://github.com/rule-codes/json", from: "0.1.0"),
                            .package(path: "../branch: \\"main\\""),
                        ],
                        targets: [.target(name: "Pair", dependencies: [.product(name: "Either", package: "either")])]
                    )
                    """
                func form(_ version: Version.Semantic) -> Sweep::Sweep.Release {
                    Fleet.Application.Tag.Release.form(
                        of: ["either", "text", "standard-library-extensions"].map { .init(name: $0, sha: Self.either, version: version) }
                    )
                }
                let early = try form(Self.first).manifest(main)
                #expect(
                    early == """
                        let package = Package(
                            name: "pair",
                            dependencies: [
                                .package(url: "https://github.com/rule-codes/either", .upToNextMinor(from: "0.1.0")),
                                .package(url: "https://github.com/rule-codes/text.git", .upToNextMinor(from: "0.1.0"), traits: ["Byte"]),
                                .package(
                                    url: "https://github.com/rule-codes/standard-library-extensions",
                                    .upToNextMinor(from: "0.1.0")
                                ),
                                .package(url: "https://github.com/swiftlang/swift-syntax.git", "604.0.0"..<"605.0.0"),
                                .package(url: "https://github.com/apple/swift-log", branch: "main"),
                                .package(url: "https://github.com/rule-codes/json", from: "0.1.0"),
                                .package(path: "../branch: \\"main\\""),
                            ],
                            targets: [.target(name: "Pair", dependencies: [.product(name: "Either", package: "either")])]
                        )
                        """
                )
                #expect(!early.contains(#"rule-codes/either", branch"#))
                let later = try form(.init(major: 1, minor: 2, patch: 0)).manifest(main)
                #expect(later.contains(#".package(url: "https://github.com/rule-codes/either", from: "1.2.0"),"#))
                #expect(try form(Self.first).manifest(early) == early)
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.Release(["either"], version: "v1") }
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.Release(["either"], version: "1.0") }
            }

            @Test
            func `a snapshot pins each row at the commit its linux sweep built and holds back a row that fails allocations`() throws {
                let checks =
                    #"{"checks":["#
                    + #"{"repository":"rule-codes/either","head":"1111111111111111111111111111111111111111","kind":"linux","state":"green","detail":"its tests pass"},"#
                    + #"{"repository":"rule-codes/either","head":"1111111111111111111111111111111111111111","kind":"allocations","state":"empty","detail":""},"#
                    + #"{"repository":"rule-codes/either","head":"9999999999999999999999999999999999999999","kind":"macos","state":"green","detail":""},"#
                    + #"{"repository":"rule-codes/pair","head":"2222222222222222222222222222222222222222","kind":"linux","state":"green","detail":""},"#
                    + #"{"repository":"rule-codes/pair","head":"2222222222222222222222222222222222222222","kind":"allocations","state":"red","detail":"3 over"},"#
                    + #"{"repository":"rule-codes/json","head":"3333333333333333333333333333333333333333","kind":"linux","state":"green","detail":""},"#
                    + #"{"repository":"rule-codes/json","head":"5555555555555555555555555555555555555555","kind":"allocations","state":"green","detail":""}"#
                    + "]}"
                let swept = try Fleet.Application.Tag.Swept(checks)
                #expect(swept.head(of: "either") == Self.either)
                #expect(swept.head(of: "testing") == nil)
                #expect(swept.reasons("either", at: Self.either).isEmpty)
                #expect(swept.reasons("pair", at: Self.pair) == ["allocations: red: 3 over"])
                #expect(swept.reasons("json", at: Self.json) == ["allocations: it read 5555555, not this commit"])
                #expect(swept.reasons("testing", at: Self.testing) == ["no linux sweep built it", "allocations: no check"])

                let snapshot = Self.snapshot.map { Fleet.Application.Tag.Pin(name: $0.name, sha: $0.sha, version: Self.first) }
                let reasons = Swift.Dictionary(uniqueKeysWithValues: snapshot.map { ($0.name, swept.reasons($0.name, at: $0.sha)) })
                let table = Fleet.Application.Tag.Table(snapshot: snapshot, takes: Self.takes, reasons: reasons)
                #expect(table.rows.filter(\.may).map(\.pin.name) == ["either"])
                #expect(table.rows[2].line == "pair \(Self.pair) closed, may not be tagged 0.1.0: allocations: red: 3 over")

                let command = try Command.parse(
                    Fleet.Application.Tag.self,
                    from: ["--version", "0.1.0", "--sweep", "--checks", "checks.json", "json"],
                    initial: .init()
                )
                #expect(command.sweep)
                #expect(command.checks == "checks.json")
            }

            @Test
            func `tag takes a version and a set, and refuses a name that is no tag or no repository`() throws {
                let command = try Command.parse(
                    Fleet.Application.Tag.self,
                    from: ["--version", "0.1.0", "--ready", "ready.json", "--closed", "either", "pair"],
                    initial: .init()
                )
                #expect(command.version == "0.1.0")
                #expect(command.repositories == ["either", "pair"])
                #expect(command.ready == "ready.json")
                #expect(command.closed)
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.Release(["either"]) }
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.Release(["either"], version: "a b") }
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.Release(["either@"], version: "0.1.0") }
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.names(["either", "either"]) }
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.names(["rule-codes/either"]) }
            }

            static func listing(_ main: Swift.String, _ tags: (name: Swift.String, sha: Swift.String)...) throws -> Fleet.Application.Tag.Listing {
                let lines = ["\(main)\trefs/heads/main"] + tags.map { "\($0.sha)\trefs/tags/\($0.name)" }
                return try #require(Fleet.Application.Tag.Listing(lines.joined(separator: "\n")))
            }

            @Test
            func `a release of one package takes every other package at its newest released version`() throws {
                let command = try Command.parse(Fleet.Application.Tag.self, from: ["pair@0.1.1", "--closed"], initial: .init())
                let release = try Fleet.Application.Tag.Release(command.repositories, version: command.version)
                #expect(release.names == ["pair"])
                let snapshot = [
                    try release.pin("pair", in: Self.listing(Self.pair, ("0.1.0", Self.json))),
                    try release.pin("either", in: Self.listing(Self.testing, ("0.1.0", Self.testing), ("0.1.3", Self.either))),
                ]
                #expect(
                    snapshot == [
                        .init(name: "pair", sha: Self.pair, version: Self.repair, earlier: Self.first),
                        .init(name: "either", sha: Self.either, role: .released, version: .init(major: 0, minor: 1, patch: 3)),
                    ]
                )
                let form = Fleet.Application.Tag.Release.form(of: snapshot)
                #expect(
                    try form.manifest(#".package(url: "https://github.com/rule-codes/either", branch: "main")"#)
                        == #".package(url: "https://github.com/rule-codes/either", .upToNextMinor(from: "0.1.3"))"#
                )
                #expect(throws: Sweep::Sweep.Release.Error.missing("rule-codes/json")) {
                    try form.manifest(#".package(url: "https://github.com/rule-codes/json", branch: "main")"#)
                }
                #expect(Fleet.Application.Tag.Takers.breaking(in: snapshot).isEmpty)
                let table = Fleet.Application.Tag.Table(snapshot: snapshot, takes: ["pair": ["either"], "either": []], reasons: [:])
                #expect(
                    table.lines == [
                        "either \(Self.either) has the tag 0.1.3",
                        "pair \(Self.pair) closed, may be tagged 0.1.1",
                        "1 of 1 rows are closed; 1 may be tagged; 1 more have the tag already",
                    ]
                )
            }

            @Test
            func `a breaking version names every package that takes it and is not in the release, and waits for its own organization alone`() throws {
                let takers = try Fleet.Application.Tag.Takers(
                    #"{"entries":[{"repository":"rule-codes/either","taken":["rule-codes/pair","rule-codes/json","rule-interfaces/stripe-api"]}]}"#
                )
                func snapshot(_ arguments: [Swift.String]) throws -> [Fleet.Application.Tag.Pin] {
                    let release = try Fleet.Application.Tag.Release(arguments)
                    let heads = ["either": Self.either, "pair": Self.pair, "json": Self.json]
                    return try release.names.map { try release.pin($0, in: Self.listing(#require(heads[$0]), ("0.1.0", Self.testing))) }
                }
                let half = try snapshot(["either@0.2.0", "pair@0.1.1"])
                #expect(takers.reasons(of: half) == ["either": ["0.2.0 breaks 0.1.0, and these take it and are not in the release: json"]])
                #expect(takers.notes(on: half) == ["either: 0.2.0 breaks 0.1.0; outside rule-codes, these take it: rule-interfaces/stripe-api"])
                let table = Fleet.Application.Tag.Table(snapshot: half, takes: ["either": [], "pair": ["either"]], reasons: takers.reasons(of: half))
                let isAnyTagged = table.rows.contains { $0.may }
                #expect(!isAnyTagged)
                #expect(takers.reasons(of: try snapshot(["either@0.2.0", "pair@0.1.1", "json@0.1.1"])).isEmpty)
                #expect(takers.reasons(of: try snapshot(["either@0.1.1"])).isEmpty)
                #expect(takers.reasons(of: try snapshot(["json@0.2.0"])) == ["json": ["0.2.0 breaks 0.1.0, and census's catalogue does not say what takes it"]])
            }

            @Test
            func `a tag that exists is kept, an older version is refused, and a package never released is no guess`() throws {
                let tagged = try Self.listing(Self.pair, ("0.1.0", Self.either), ("0.2.0", Self.json))
                #expect(
                    try Fleet.Application.Tag.Release(["pair"], version: "0.1.0").pin("pair", in: tagged)
                        == .init(name: "pair", sha: Self.either, role: .released, version: Self.first)
                )
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.Release(["pair@0.1.1"]).pin("pair", in: tagged) }
                let bare = try Self.listing(Self.testing)
                let one = try Fleet.Application.Tag.Release(["pair@0.1.1"])
                #expect(try one.pin("testing", in: bare) == .init(name: "testing", sha: Self.testing, role: .outside))
                #expect(throws: Fleet.Error.self) { try one.pin("testing", in: bare, beneath: .row) }
                #expect(
                    try Fleet.Application.Tag.Release(["pair"], version: "0.1.0").pin("testing", in: bare, beneath: .row, built: Self.json)
                        == .init(name: "testing", sha: Self.json, version: Self.first)
                )
                #expect(Fleet.Application.Tag.Listing("\(Self.either)\trefs/tags/0.1.0") == nil)
            }

            @Test
            func `tag refuses --push as an unknown option`() throws {
                let error = #expect(throws: (any Swift.Error).self) {
                    try Command.parse(Fleet.Application.Tag.self, from: ["--version", "0.1.0", "--push", "either"], initial: .init())
                }
                let refusal = "\(try #require(error))"
                #expect(refusal.contains("push"), "\(refusal)")
                #expect(refusal.lowercased().contains("unknown"), "\(refusal)")
            }

            @Test
            func `census's readiness names what a commit lacks, and one it never read`() throws {
                let ready = try Fleet.Application.Tag.Readiness(
                    #"{"ready": [{"repository": "rule-codes/Pair", "head": "a", "ready": false, "missing": []}, {"repository": "rule-codes/json", "head": "b", "ready": true},"#
                        + #"{"head": "c", "missing": ["x"]}, {"repository": "rule-codes/either", "head": "d", "ready": true, "missing": []}]}"#
                )
                #expect(ready.missing("pair", at: "a") == ["census: not ready"])
                #expect(ready.missing("json", at: "b") == ["census: not ready"])
                #expect(ready.missing("either", at: "d").isEmpty)
                #expect(ready.missing("testing", at: "e") == ["census: no reading of rule-codes/testing"])
                #expect(ready.heads.count == 3)
            }

            @Test
            func `an answer of census that is not JSON, or lacks its array, is refused by its name`() {
                for (text, said) in [("no JSON", "census's readiness is not JSON: "), ("{}", "census's readiness holds no ready array")] {
                    #expect { try Fleet.Application.Tag.Readiness(text) } throws: { "\($0)".contains(said) }
                }
                for (text, said) in [("no JSON", "census's checks are not JSON: "), ("{}", "census's checks hold no checks array")] {
                    #expect { try Fleet.Application.Tag.Swept(text) } throws: { "\($0)".contains(said) }
                }
                for (text, said) in [("no JSON", "census's catalogue is not JSON: "), ("{}", "census's catalogue holds no entries array")] {
                    #expect { try Fleet.Application.Tag.Takers(text) } throws: { "\($0)".contains(said) }
                }
            }

            @Test
            func `a check that lacks a part is left out, and a sweep that is red is a reason`() throws {
                let swept = try Fleet.Application.Tag.Swept(
                    #"{"checks": [{"repository": "rule-codes/pair", "kind": "linux", "head": "a"}, {"repository": "rule-codes/json", "kind": "linux", "head": "b", "state": "red"},"#
                        + #"{"repository": "rule-codes/json", "kind": "allocations", "head": "b", "state": "excepted"}]}"#
                )
                #expect(swept.head(of: "pair") == nil)
                #expect(swept.reasons("json", at: "b") == ["the linux sweep: red: "])
                let takers = try Fleet.Application.Tag.Takers(#"{"entries": [{"repository": "a/b"}, {"taken": ["x"]}, {"repository": "A/C", "taken": ["X/Y", 1]}]}"#)
                #expect(takers.taken == ["a/c": ["x/y"]])
            }

            @Test
            func `a pin is an entry of the list in its role, and one that is no commit is refused`() throws {
                for (role, listed) in [(Fleet.Application.Tag.Pin.Role.row, Sweep::Sweep.List.Role.row), (.released, .released), (.outside, .outside)] {
                    let entry = try Fleet.Application.Tag.Pin(name: "pair", sha: Self.pair, role: role, version: Self.first).entry
                    #expect(entry.role == listed && entry.name == "pair" && "\(entry.commit)" == Self.pair && entry.version == Self.first)
                }
                #expect { try Fleet.Application.Tag.Pin(name: "pair", sha: "main").entry } throws: { "\($0)".contains("main is not the commit of pair") }
            }

            static func resolved(_ location: Swift.String, _ state: Swift.String) -> Swift.String {
                #"{"identity": "x", "kind": "remoteSourceControl", "location": "\#(location)", "state": {"revision": "\#(either)"\#(state)}}"#
            }

            @Test
            func `the packages from outside are listed by name, and one that no version holds is refused`() throws {
                func packages(_ pins: Swift.String...) throws -> [Sweep::Sweep.List.Entry] {
                    try Fleet.Application.Tag.packages(in: #"{"pins": [\#(pins.joined(separator: ", "))], "version": 3}"#)
                }
                let entries = try packages(Self.resolved("https://github.com/b/b", #", "version": "0.1.0""#), Self.resolved("https://github.com/a/a", ""))
                #expect(entries.map(\.name) == ["a/a", "b/b"])
                #expect(entries.map(\.version) == [nil, Self.first])
                #expect(entries.allSatisfy { $0.role == .package })
                #expect { try packages(Self.resolved("https://github.com/rule-codes/a", "")) } throws: {
                    "\($0)".contains("rule-codes/a resolved to no version, so no list can hold it: it is a repository of the fleet")
                }
                #expect { try packages(Self.resolved("https://github.com/a/a", #", "branch": "main""#)) } throws: {
                    "\($0)".contains("a/a resolved to no version, so no list can hold it: it is held by a branch")
                }
            }

            @Test
            func `a listing without main, and one of many lines, are told apart`() {
                #expect(Fleet.Application.Tag.Listing("") == nil)
                #expect(Fleet.Application.Tag.Listing("\(Self.either)\trefs/heads/main\tmore") == nil)
                #expect(Fleet.Application.Tag.Listing("\(Self.pair)\trefs/heads/next\n\(Self.either)\trefs/heads/main")?.main == Self.either)
            }

            @Test
            func `a set takes no name that is empty or hidden, and a folder that cannot be made ends it`() {
                for name in ["", ".hidden"] { #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.names([name]) } }
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Tag.root("/dev/null/tag") }
            }

            @Test
            func `a repository whose dependencies are not known takes none, and one without a result says so`() {
                let snapshot = [Fleet.Application.Tag.Pin(name: "either", sha: Self.either, version: Self.first)]
                let closure = Fleet.Application.Tag.Closure(snapshot: snapshot, takes: [:])
                #expect(closure.closed == ["either"])
                #expect(closure.reach(of: "either").isEmpty)
                let reasons = Fleet.Application.Tag.Table.reasons(of: snapshot, results: [], readiness: .init(), manifests: [:])
                #expect(reasons == ["either": ["the composition gave it no result", "census: no reading of rule-codes/either"]])
            }

            @Test
            func `a package never released is pinned at main where no sweep built it`() throws {
                let release = try Fleet.Application.Tag.Release(["pair"], version: "0.1.0")
                #expect(try release.pin("testing", in: Self.listing(Self.testing), beneath: .row) == .init(name: "testing", sha: Self.testing, version: Self.first))
            }

            @Test
            func `a breaking version that nothing elsewhere takes, or that the catalogue does not know, has no note`() throws {
                let snapshot = ["either", "pair"].map { Fleet.Application.Tag.Pin(name: $0, sha: Self.either, version: .init(major: 0, minor: 2, patch: 0), earlier: Self.first) }
                let takers = try Fleet.Application.Tag.Takers(#"{"entries": [{"repository": "rule-codes/either", "taken": ["rule-codes/json"]}]}"#)
                #expect(takers.notes(on: snapshot).isEmpty)
            }
        }
    }
#endif
