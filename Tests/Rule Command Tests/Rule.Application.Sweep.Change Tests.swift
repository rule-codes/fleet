#if Command && !os(Windows)
    import Git
    import JSON
    import NIST_FIPS_180
    import Rule
    import Rule_Composition
    import Rule_Sweep
    import Sweep
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Sweep.Change Tests` {
        typealias Listings = `Rule.Application.Sweep.Listing Tests`

        static func lists(in work: Swift.String, also: Swift.String? = nil) async throws -> (before: Rule::Rule.Sweep.List, after: Rule::Rule.Sweep.List) {
            let entries = try await Listings.list(in: work).entries
            let after = try await Listings.move("leaf", in: work)
            let second = if let also { try await Listings.move(also, in: work).description } else { "" }
            let heads = entries.map { Rule.Application.Sweep.Heads.Entry(name: $0.repository, owner: $0.owner, sha: $0.sha.description) }
            try Rule.Application.Compose.make("\(work)/work")
            try Rule.Application.Compose.write(Rule.Application.Sweep.Heads.text(heads), at: "\(work)/work/heads.json")
            let read = try Rule.Application.Sweep.heads("\(work)/work/heads.json")
            let nodes = try await Listings.graph(of: read, into: "\(work)/fleet", from: work).values.sorted { $0.name < $1.name }
            try Rule.Application.Compose.write(JSON.array(nodes.map(\.json)).serialize(), at: "\(work)/work/graph.json")
            var command = Rule.Application.Sweep.Change()
            command.repository = "rule-codes/leaf"
            command.before = read["leaf"]?.sha ?? ""
            command.after = after.description
            command.work = "\(work)/work"
            command.fleet = "\(work)/fleet"
            if let also { command.also = ["rule-codes/\(also) \(read[also]?.sha ?? "") \(second)"] }
            let lists = try #require(try await command.lists(site: "\(work)/origin"))
            command.repository = "unrelated"
            command.also = []
            #expect(try await command.lists(site: "\(work)/origin") == nil)
            return lists
        }

        @Test(.timeLimit(.minutes(5)))
        func `the lists of a change hold every dependent as a row and differ in the changed repository alone, and compare judges their records`() async throws {
            let work = try Listings.folder()
            defer { Rule.Application.Sweep.remove(work) }
            let (before, after) = try await Self.lists(in: work)
            #expect(before.rows.sorted() == ["app", "core"])
            #expect(before.repositories.map(\.name) == ["app", "core", "leaf"])
            #expect(try before.changes(to: after).map(\.after.name) == ["leaf"])
            #expect(before.digest != after.digest)

            let sweeps = "\(work)/sweeps"
            try Rule.Application.Compose.make("\(sweeps)/lists")
            for list in [before, after] { try Rule.Application.Compose.write(list.text, at: "\(sweeps)/\(Rule::Rule.Sweep.List.file(list.digest))") }
            func record(_ list: Rule::Rule.Sweep.List, at time: Swift.String, app: Swift.String, core: Swift.String) throws {
                try Rule.Application.Compose.make("\(sweeps)/records/linux-probe")
                let results = [("app", app), ("core", core)].map {
                    #"{"name":"\#($0.0)","owner":"rule-codes","state":"\#($0.1)","detail":"d","part":"linux-1","tests":2,"passed":2}"#
                }
                try Rule.Application.Compose.write(
                    #"{"list":"\#(list.digest.hex)","results":[\#(results.joined(separator: ","))]}"#,
                    at: "\(sweeps)/records/linux-probe/\(time)-1.json"
                )
            }
            var command = Rule.Application.Sweep.Compare()
            command.before = before.digest.hex
            command.after = after.digest.hex
            command.platforms = ["linux"]
            command.sweeps = sweeps
            try record(before, at: "1", app: "green", core: "green")
            #expect(try command.comparisons()[0].dependents.map(\.outcome) == [.unchecked, .unchecked])

            try record(after, at: "2", app: "green", core: "green")
            let passed = try command.comparisons()[0]
            #expect(passed.passed)
            #expect(passed.name == "leaf")
            let json = Rule.Application.Sweep.Compare.json(passed)
            #expect(Swift.Bool(json["passed"]) == true)
            #expect(json["dependents"].array?.count == 2)

            try record(after, at: "3", app: "red", core: "green")
            #expect(try command.comparisons()[0].dependents.map(\.outcome) == [.broken, .passed])
            #expect(try !command.comparisons()[0].passed)
            try record(before, at: "4", app: "red", core: "notrun")
            #expect(try command.comparisons()[0].dependents.map(\.outcome) == [.red, .unchecked])
            command.platforms = ["linux", "macos"]
            #expect(try !command.comparisons()[0].passed)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a change in two repositories is one pair of lists, and compare answers for each with the whole set`() async throws {
            let work = try Listings.folder()
            defer { Rule.Application.Sweep.remove(work) }
            let (before, after) = try await Self.lists(in: work, also: "core")
            #expect(before.rows.sorted() == ["app", "core"])
            #expect(try before.changes(to: after).map(\.after.name) == ["core", "leaf"])
            let sweeps = "\(work)/sweeps"
            try Rule.Application.Compose.make("\(sweeps)/lists")
            for list in [before, after] { try Rule.Application.Compose.write(list.text, at: "\(sweeps)/\(Rule::Rule.Sweep.List.file(list.digest))") }
            var command = Rule.Application.Sweep.Compare()
            command.before = before.digest.hex
            command.after = after.digest.hex
            command.platforms = ["linux"]
            command.sweeps = sweeps
            let comparisons = try command.comparisons()
            #expect(comparisons.map(\.name) == ["core", "leaf"])
            #expect(comparisons.map { $0.dependents.map(\.name).sorted() } == [["app", "core"], ["app", "core"]])
            let json = Rule.Application.Sweep.Compare.json(comparisons[0], together: comparisons)
            #expect(json["together"].array?.map { Swift.String($0["repository"]) } == ["rule-codes/core", "rule-codes/leaf"])
        }

        @Test func `two lists that differ in no repository, or name others, are no change`() throws {
            let commits = try ["1", "2"].map { try #require(Git.Object.ID(rawValue: Swift.String(repeating: $0, count: 40))) }
            func list(_ leaf: Swift.Int, _ core: Swift.Int, name: Swift.String = "core") throws -> Rule::Rule.Sweep.List {
                try .init([
                    .init(name: "app", sha: commits[0], role: .row), .init(name: name, sha: commits[core], role: .outside),
                    .init(name: "leaf", sha: commits[leaf], role: .outside),
                ])
            }
            #expect(try list(0, 0).changes(to: list(1, 0)).map(\.before.name) == ["leaf"])
            #expect(try list(0, 0).changes(to: list(1, 1)).map(\.before.name) == ["core", "leaf"])
            #expect(throws: Rule::Rule.Error.self) { try list(0, 0).changes(to: list(0, 0)) }
            #expect(throws: Rule::Rule.Error.self) { try list(0, 0).changes(to: list(1, 0, name: "dart")) }
        }
    }
#endif
