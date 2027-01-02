#if Command
    import Cardinal
    import Git
    import NIST_FIPS_180
    import Fleet
    import Sweep
    import Fleet_Test_Support
    import Testing
    import Time

    @testable import Fleet_Sweep

    @Suite(.instance) struct `Fleet.Sweep.Batch Tests` {
        typealias Batch = Fleet.Sweep.Batch
        typealias List = Sweep::Sweep.List
        typealias Outcome = Sweep::Sweep.Comparison.Outcome

        static func commit(_ digit: Swift.Int) throws -> Git.Object.ID {
            try #require(Git.Object.ID(rawValue: Swift.String(repeating: "\(digit)", count: 40)))
        }

        static func change(_ name: Swift.String, _ before: Swift.Int = 0, _ after: Swift.Int = 1, at seconds: Swift.Int64, breaking: Swift.Set<Swift.String> = ["app", "web"]) throws -> Batch.Change {
            let move = Batch.Move(
                repository: .init(owner: "rule-codes", name: name),
                before: try commit(before),
                after: try commit(after),
                at: .init(secondsSinceUnixEpoch: seconds)
            )
            return .init(moves: [move], dependents: breaking)
        }

        static func before(_ leaves: [Swift.String]) throws -> List {
            let rows = try ["app", "web"].map { List.Entry(name: $0, commit: try commit(0)) }
            return try .init(listing: rows + leaves.map { .init(name: $0, commit: try commit(0), role: .outside) })
        }

        struct Judged {
            var outcomes: [[Outcome]]
            var reasons: [[Swift.String?]]
            var measured: [[Swift.String]]
        }

        static func judged(
            _ batch: Batch,
            from before: List,
            first: [[Swift.String]] = [],
            state: (Swift.String, [Swift.String: Git.Object.ID]) throws -> Sweep::Sweep.State
        ) throws -> Judged {
            var records: [NIST.FIPS.`180`.Digest: [Swift.String: [Sweep::Sweep.Result]]] = [:]
            var measured: [[Swift.String]] = []
            func measure(_ list: List) throws {
                let commits = Swift.Dictionary(uniqueKeysWithValues: list.entries.map { ($0.name, $0.commit) })
                measured.append(list.rows)
                records[list.digest] = [
                    "linux": try list.rows.map {
                        let state = try state($0, commits)
                        return .init(name: $0, owner: "rule-codes", state: state, detail: "it is \(state)", part: "1", tests: 1, passed: state == .green ? 1 : 0)
                    }
                ]
            }
            try measure(try batch.list(from: before, with: batch.changes.count, measuring: Swift.Set(before.rows)))
            while true {
                let verdict = try batch.judged(from: before, on: ["linux"]) { digest throws(Fleet.Error) in records[digest] ?? [:] }
                guard let next = verdict.next else {
                    return .init(
                        outcomes: verdict.comparisons.map { $0.dependents.map(\.outcome) },
                        reasons: verdict.comparisons.map { $0.dependents.map(\.reason) },
                        measured: measured
                    )
                }
                #expect(verdict.platforms == ["linux"])
                #expect(verdict.comparisons.contains { !$0.passed })
                #expect(records[next.digest] == nil, "a list is measured twice")
                try measure(next)
            }
        }

        @Test func `a group that passes takes one sweep, and each change passes`() throws {
            let names = ["a", "b", "c", "d"]
            let batch = try Batch(try names.enumerated().map { try Self.change($0.element, at: Swift.Int64($0.offset)) })
            let judged = try Self.judged(batch, from: try Self.before(names)) { _, _ in .green }
            #expect(judged.measured == [["app", "web"]])
            #expect(judged.outcomes == Swift.Array(repeating: [.passed, .passed], count: 4))
        }

        @Test(arguments: [0, 1, 2, 3])
        func `the one change that breaks a dependent is found, and every other change stands`(culprit: Swift.Int) throws {
            let names = ["a", "b", "c", "d"]
            let batch = try Batch(try names.enumerated().map { try Self.change($0.element, at: Swift.Int64($0.offset)) })
            let broken = try Self.commit(1)
            let judged = try Self.judged(batch, from: try Self.before(names)) { row, commits in
                row == "app" && commits[names[culprit]] == broken ? .red : .green
            }
            #expect(judged.measured == [["app", "web"], ["app"], ["app"], ["app"]])
            #expect(judged.outcomes.map { $0[0] } == names.indices.map { $0 < culprit ? .passed : $0 == culprit ? .broken : .red })
            #expect(judged.outcomes.map { $0[1] } == [.passed, .passed, .passed, .passed])
            #expect(judged.reasons[culprit][0] == "linux: it is red")
            if culprit < 3 { #expect(judged.reasons[3][0] == "linux: broken already by rule-codes/\(names[culprit]) 111111111111") }
        }

        @Test func `a dependent that only one change reaches needs no search`() throws {
            let batch = try Batch([try Self.change("a", at: 0, breaking: ["web"]), try Self.change("b", at: 1, breaking: ["app"])])
            let broken = try Self.commit(1)
            let judged = try Self.judged(batch, from: try Self.before(["a", "b"])) { row, commits in row == "app" && commits["b"] == broken ? .red : .green }
            #expect(judged.measured == [["app", "web"], ["app"]])
            #expect(judged.outcomes == [[.passed], [.broken]])
        }

        @Test func `a dependent that fails without the changes counts against none`() throws {
            let batch = try Batch([try Self.change("a", at: 0), try Self.change("b", at: 1)])
            let judged = try Self.judged(batch, from: try Self.before(["a", "b"])) { row, _ in row == "app" ? .red : .green }
            #expect(judged.measured == [["app", "web"], ["app"]])
            #expect(judged.outcomes == [[.red, .passed], [.red, .passed]])
        }

        @Test func `what does not build on a broken dependent holds no other change`() throws {
            let batch = try Batch([try Self.change("a", at: 0), try Self.change("b", at: 1), try Self.change("c", at: 2)])
            let broken = try Self.commit(1)
            let judged = try Self.judged(batch, from: try Self.before(["a", "b", "c"])) { row, commits in
                commits["b"] == broken ? (row == "app" ? .red : .notbuilt) : .green
            }
            #expect(judged.outcomes == [[.passed, .passed], [.broken, .unchecked], [.red, .red]])
        }

        @Test func `two changes of one repository are told apart by its commits, in whatever order they are named`() throws {
            let batch = try Batch([try Self.change("a", 0, 2, at: 9), try Self.change("a", 0, 1, at: 3)])
            #expect(batch.changes.map(\.time.seconds) == [3, 9])
            let broken = try Self.commit(2)
            let judged = try Self.judged(batch, from: try Self.before(["a"])) { row, commits in row == "app" && commits["a"] == broken ? .red : .green }
            #expect(judged.outcomes == [[.passed, .passed], [.broken, .passed]])
        }

        @Test func `a group whose last sweep gave no result leaves each change unchecked`() throws {
            let batch = try Batch([try Self.change("a", at: 0, breaking: ["app"])])
            let after = try Self.commit(1)
            let judged = try Self.judged(batch, from: try Self.before(["a"])) { _, commits in commits["a"] == after ? .notrun : .green }
            #expect(judged.outcomes == [[.unchecked]])
            #expect(judged.reasons == [["linux: not proven after the change (notrun): it is notrun"]])
        }

        @Test func `a search whose sweep gave no result names the changes that are left`() throws {
            let batch = try Batch([try Self.change("a", at: 0), try Self.change("b", at: 1)])
            let moved = try Self.commit(1)
            let judged = try Self.judged(batch, from: try Self.before(["a", "b"])) { row, commits in
                guard row == "app", commits["a"] == moved else { return .green }
                return commits["b"] == moved ? .red : .notrun
            }
            #expect(judged.outcomes == [[.unchecked, .passed], [.unchecked, .passed]])
            #expect(judged.reasons[0][0]?.hasSuffix("rule-codes/a 111111111111, rule-codes/b 111111111111") == true)
        }

        @Test func `a group is kept as text, and jobs that state one change are one change`() throws {
            let batch = try Batch([try Self.change("a", at: 0), try Self.change("b", at: 1)])
            #expect(try Batch(json: batch.text) == batch)
            let twice = try Batch([try Self.change("a", at: 0, breaking: ["app"]), try Self.change("a", at: 0, breaking: ["web"])])
            #expect(twice.changes.map(\.dependents) == [["app", "web"]])
            #expect(throws: Fleet.Error.self) { try Batch(json: "{}") }
            #expect(throws: Fleet.Error.self) { try Batch(json: #"{"changes":[{"moves":[{"repository":"a"}]}]}"#) }
            #expect(throws: Fleet.Error.self) { try Batch(json: "no group") }
        }
    }
#endif
