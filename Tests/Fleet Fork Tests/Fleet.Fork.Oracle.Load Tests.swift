#if Command
    import Fleet
    import Fleet_Fork
    import Fleet_Sweep
    import Testing

    @Suite struct `Fleet.Fork.Oracle.Load Tests` {
        typealias Oracle = Fleet.Fork.Oracle

        static func report(failing: Swift.Set<Swift.String> = [], without lost: Swift.Set<Swift.String> = []) -> [Swift.String] {
            let cases = ["testA", "testB"].filter { !lost.contains($0) }.map { name in
                "<testcase classname=\"M.T\" name=\"\(name)\">\(failing.contains(name) ? "<failure message=\"failure\"></failure>" : "")</testcase>"
            }
            return ["<testsuites>\(cases.joined())</testsuites>"]
        }

        let tests = Oracle.Listing(tests: ["M.T/testA", "M.T/testB"])

        @Test func `a test that fails in one run is taken out, and the others run on, up to three times`() {
            var load = Oracle.Load(tests)
            load.take(reports: Self.report())
            load.take(reports: Self.report(failing: ["testA"]))
            #expect(load.failed.tests == ["M.T/testA"])
            #expect(load.failures == [.init(suite: "M.T", name: "testA", message: "failure")])
            #expect(!load.isOver)
            load.take(reports: Self.report(failing: ["testA"]))
            #expect(load.isOver)
            #expect(load.failed.tests == ["M.T/testA"])
            #expect(load.pending.tests == ["M.T/testB"])
            #expect(load.results(of: "M.T/testA") == 2)
            #expect(load.results(of: "M.T/testB") == 3)
        }

        @Test func `no run is needed without a test, nor once every test failed`() {
            #expect(Oracle.Load(.init(tests: [])).isOver)
            var load = Oracle.Load(tests)
            load.take(reports: Self.report(failing: ["testA", "testB"]))
            #expect(load.isOver)
            #expect(load.runs == 1)
        }

        @Test func `a run that lost a test says nothing of the original, and is a failure of the fork`() {
            var original = Oracle.Load(tests)
            original.take(reports: Self.report(without: ["testB"]))
            #expect(original.failed.tests.isEmpty)
            #expect(original.results(of: "M.T/testB") == 0)
            var fork = Oracle.Load(tests)
            fork.take(reports: Self.report(without: ["testB"]), isLossFailure: true)
            #expect(fork.failed.tests == ["M.T/testB"])
            #expect(fork.failures == [.init(suite: "M.T", name: "testB", message: "it gave no result in a run of the whole suite")])
        }

        @Test func `the original runs on for a sought test up to twenty runs more, and each side's runs are counted`() {
            var original = Oracle.Load(tests)
            var fork = Oracle.Load(tests)
            for _ in 0..<Oracle.Load.most {
                original.take(reports: Self.report())
                fork.take(reports: Self.report(failing: ["testA"]), isLossFailure: true)
            }
            let sought = Oracle.Listing(tests: ["M.T/testA"])
            #expect(original.isOver)
            #expect(!original.isOver(for: sought))
            #expect(original.isOver(for: .init(tests: [])))
            #expect(Oracle.Load.counts(of: "M.T/testA", fork: fork, original: original) == "the fork failed 2 of 2 runs, the original 0 of 3")
            var later = original
            later.take(reports: Self.report(failing: ["testA"]))
            #expect(later.isOver(for: sought))
            #expect(Oracle.Load.counts(of: "M.T/testA", fork: fork, original: later) == "the fork failed 2 of 2 runs, the original 1 of 4")
            for _ in 0..<Oracle.Load.more { original.take(reports: Self.report()) }
            #expect(original.runs == 23)
            #expect(original.isOver(for: sought))
        }

        @Test func `no further run of the original starts where it would pass the time limit`() {
            #expect(!Oracle.Load.isLate(spent: .zero, last: .zero))
            #expect(!Oracle.Load.isLate(spent: .seconds(1000), last: .seconds(100)))
            #expect(Oracle.Load.isLate(spent: .seconds(1100), last: .seconds(100)))
        }

        @Test func `a failure for the spread of its times alone is none under load`() {
            var load = Oracle.Load(tests)
            load.take(reports: Self.report(failing: ["testA"]), spread: ["T.testA"])
            #expect(load.failed.tests.isEmpty)
            #expect(load.results(of: "M.T/testA") == 1)
        }

        @Test func `the error lines of a failed test are its own, on Linux and on macOS, and its message is the first`() {
            let failure = Fleet.Sweep.XUnit.Failure(suite: "M.T", name: "testA", message: "failure")
            let linux = "/a/T.swift:4: error: T.testA : XCTAssertTrue failed\n/a/T.swift:9: error: T.testB : XCTAssertNil failed\n"
            #expect(Oracle.errors(of: failure, in: [linux, linux]) == ["/a/T.swift:4: error: T.testA : XCTAssertTrue failed"])
            #expect(Oracle.explained(failure, in: [linux]).message == "XCTAssertTrue failed")
            let macos = "/a/T.swift:4: error: -[M.T testA] : XCTAssertTrue failed\n"
            #expect(Oracle.explained(failure, in: [macos]).message == "XCTAssertTrue failed")
            #expect(Oracle.errors(of: failure, in: [""]) == ["failure"])
            #expect(Oracle.explained(failure, in: [""]) == failure)
        }

        @Test func `any number of further runs has a sum, and so has any time`() {
            var original = Oracle.Load(tests)
            original.take(reports: Self.report())
            #expect(!original.isOver(for: tests, more: .max))
            #expect(original.isOver(for: tests, more: -2))
            #expect(!original.isOver(for: tests, more: -1))
            #expect(Oracle.Load.isLate(spent: .init(attoseconds: .max), last: .seconds(1)))
        }

        @Test func `a test that never failed is counted as one failure of the run before`() {
            let fork = Oracle.Load(tests)
            var original = Oracle.Load(tests)
            original.take(reports: Self.report())
            #expect(Oracle.Load.counts(of: "M.T/testA", fork: fork, original: original) == "the fork failed 1 of 1 runs, the original 0 of 1")
        }

        @Test func `a line of another shape states no error of a test`() {
            let failure = Fleet.Sweep.XUnit.Failure(suite: "M.T", name: "testA", message: "failure")
            let log = "Build complete!\n/a/T.swift:4: error: cannot find 'a'\n/a/T.swift:4: error: T.testA : XCTAssertTrue failed\n"
            #expect(Oracle.errors(of: failure, in: [log]) == ["/a/T.swift:4: error: T.testA : XCTAssertTrue failed"])
        }
    }
#endif
