#if Command
    import Fleet
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Log Tests` {
        typealias Log = Fleet.Composition.Log

        @Test func `counts whose sum is no number are no count, and neither is a line without a number`() {
            let most = "✔ Test run with \(Swift.Int.max) tests in 1 suite passed after 0.1 seconds.\n"
            #expect(Log.tests(in: most) == .max)
            #expect(Log.tests(in: most + most) == nil)
            #expect(Log.tests(in: "✔ Test run with \(Swift.Int.max)0 tests in 1 suite passed after 0.1 seconds.\n") == nil)
            #expect(Log.tests(in: "✔ Test run with many tests\nExecuted by hand\n") == nil)
        }

        @Test(arguments: [
            ("◇ Test run started.\n✔ Test run with 2 tests in 1 suite passed after 0.1 seconds.\n", true),
            ("◇ Test run started.\n✘ Test run with 2 tests in 1 suite failed after 0.1 seconds with 1 issue.\n", true),
            ("◇ Test run started.\n✔ Test run with 2 tests in 1 suite passed after 0.1 seconds.\n◇ Test run started.\n", false), ("◇ Test run started.\n", false),
            ("Test Suite 'All tests' started at 2026-01-01\nTest Suite 'All tests' passed at 2026-01-01\n", true),
            ("Test Suite 'Selected tests' started at 2026-01-01\nTest Suite 'Selected tests' failed at 2026-01-01\n", true),
            ("Test Suite 'All tests' started at 2026-01-01\nTest Suite 'P' passed at 2026-01-01\n", false),
            ("Test Suite 'All tests' started at 2026-01-01\n✔ Test run with 0 tests in 0 suites passed after 0.1 seconds.\n", false),
            ("Test Suite 'All tests' passed at 2026-01-01\n◇ Test run started.\n", false), ("Build complete!\n", false), ("", false),
        ])
        func `the tests are complete where each run that began has ended, and one did`(log: Swift.String, isComplete: Swift.Bool) {
            #expect(Log.completed(log) == isComplete, "\(log)")
        }

        @Test func `a log is quoted by its last 15 lines that say something`() {
            #expect(Log.quoted(" \n\t\n") == "it wrote nothing")
            let lines = (1...17).map { "line \($0)" }
            #expect(Log.quoted(lines.joined(separator: "\n \n") + "\n\n") == "its output ends:\n" + lines.suffix(15).joined(separator: "\n"))
        }

        @Test func `a link that ends with a bell and a short escape are taken out too`() {
            #expect(Log.plain("\u{1B}]8;;https://a.b\u{07}text\u{1B}]8;;\u{07} on") == "text on")
            #expect(Log.plain("\u{1B}7kept\u{1B}8") == "kept")
            #expect(Log.plain("end\u{1B}") == "end\u{1B}")
        }

        @Test func `a test case that failed counts beside a spread alone`() {
            let spread = "/a/P.swift:1: error: P.testSpread : failed: The relative standard deviation of the measurements is 12.5% which is higher than the max allowed of 10.0%.\n"
            #expect(!Log.failed(in: "Test Case 'P.testOther' failed (0.1 seconds)\n"))
            #expect(!Log.failed(in: spread + "Test Case 'P.testSpread' failed (0.1 seconds)\n"))
            #expect(Log.failed(in: spread + "Test Case 'P.testOther' failed (0.1 seconds)\n"))
            #expect(!Log.failed(in: spread + "Test Case 'P.testOther' passed (0.1 seconds)\n"))
        }

        @Test func `a test program that did not start is told by its error, and 300 characters of it`() {
            let line = "error: posix_spawn error: " + Swift.String(repeating: "x", count: 400)
            #expect(Log.unstarted(in: "Building\n\(line)\n") == Swift.String(line.prefix(300)))
            #expect(Log.unstarted(in: "Building\nerror: x\n") == nil)
        }

        @Test func `a path is told from the member on, with what stands before the path`() {
            #expect(Log.shortened("  error at /r/packages/optics/A.swift:3") == "  error at optics/A.swift:3")
            #expect(Log.shortened("/r/packages/optics/A.swift:3") == "optics/A.swift:3")
            #expect(Log.shortened("/r/other/A.swift:3") == "/r/other/A.swift:3")
        }

        @Test func `a note names each test that could not be measured, after what was said`() {
            let spread = "/a/P.swift:1: error: P.testSpread : failed: The relative standard deviation of the measurements is 12.5% which is higher than the max allowed of 10.0%.\n"
            #expect(Log.note("12 tests", "no spread") == "12 tests")
            #expect(Log.note("12 tests", spread) == "12 tests; could not be measured: P.testSpread")
            #expect(Log.note("", spread) == "could not be measured: P.testSpread")
            #expect(Log.stated(by: "/a/P.swift:1: error: no test is named") == nil)
        }

        @Test func `the first error of an unread report is the one told, wherever it stands in its line`() {
            #expect(Log.unread(in: "a error: Line x, error: Line 12: bad, error: Line 13: worse") == "error: Line 12: bad, error: Line 13: worse")
            #expect(Log.unread(in: "error: Line 12 bad") == nil)
        }

        @Test func `an error of traits that names no package that asks is passed over`() {
            #expect(Log.undeclared(in: "error: Trait 'X' is not declared by package 'lens'").isEmpty)
            #expect(Log.undeclared(in: "error: Package 'optics' has traits").isEmpty)
            #expect(Log.undeclared(in: "error: Trait 'X' enabled by parent packages 'a', 'b' is not declared by package 'lens'").map(\.package) == ["a", "b"])
        }
    }
#endif
