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

        static func lists(in work: Swift.String) async throws -> (before: Rule::Rule.Sweep.List, after: Rule::Rule.Sweep.List) {
            let entries = try await Listings.list(in: work).entries
            let after = try await Listings.move("leaf", in: work)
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
            let lists = try #require(try await command.lists(site: "\(work)/origin"))
            command.repository = "unrelated"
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
            #expect(try before.change(to: after).after.name == "leaf")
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
            #expect(try command.comparison().dependents.map(\.outcome) == [.unchecked, .unchecked])

            try record(after, at: "2", app: "green", core: "green")
            let passed = try command.comparison()
            #expect(passed.passed)
            #expect(passed.name == "leaf")
            let json = Rule.Application.Sweep.Compare.json(passed)
            #expect(Swift.Bool(json["passed"]) == true)
            #expect(json["dependents"].array?.count == 2)

            try record(after, at: "3", app: "red", core: "green")
            #expect(try command.comparison().dependents.map(\.outcome) == [.broken, .passed])
            #expect(try !command.comparison().passed)
            try record(before, at: "4", app: "red", core: "notrun")
            #expect(try command.comparison().dependents.map(\.outcome) == [.red, .unchecked])
            command.platforms = ["linux", "macos"]
            #expect(try !command.comparison().passed)
        }

        @Test func `two lists that differ in more than one repository are no change`() throws {
            let commits = try ["1", "2"].map { try #require(Git.Object.ID(rawValue: Swift.String(repeating: $0, count: 40))) }
            func list(_ leaf: Swift.Int, _ core: Swift.Int) throws -> Rule::Rule.Sweep.List {
                try .init([
                    .init(name: "app", sha: commits[0], role: .row), .init(name: "core", sha: commits[core], role: .outside),
                    .init(name: "leaf", sha: commits[leaf], role: .outside),
                ])
            }
            #expect(try list(0, 0).change(to: list(1, 0)).before.name == "leaf")
            #expect(throws: Rule::Rule.Error.self) { try list(0, 0).change(to: list(1, 1)) }
            #expect(throws: Rule::Rule.Error.self) { try list(0, 0).change(to: list(0, 0)) }
        }
    }
#endif
