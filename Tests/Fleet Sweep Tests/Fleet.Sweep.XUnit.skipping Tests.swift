#if Command
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.XUnit.skipping Tests` {
        typealias XUnit = Fleet.Sweep.XUnit

        static let report = """
            <?xml version="1.0" encoding="UTF-8"?>
            <testsuites>
            <testsuite name="TestResults" errors="0" tests="3" failures="0" skipped="0" time="1.0">
            <testcase classname="LibTests.Lib" name="testRuns" time="0.1">
            </testcase>
            <testcase classname="LibTests.Lib" name="testSkips" time="0.1">
            </testcase>
            <testcase classname="LibTests.Other" name="testSkips" time="0.1">
            </testcase>
            </testsuite>
            </testsuites>
            """

        @Test(arguments: ["-[LibTests.Lib testSkips]", "Lib.testSkips"])
        func `a test that the log says was skipped is skipped in the report, and no other`(name: Swift.String) {
            let log = "Test Case '\(name)' started at x\nTest Case '\(name)' skipped (0.1 seconds)\nTest Case 'Lib.testRuns' passed (0.1 seconds)\n"
            let written = XUnit.skipping(in: Self.report, log: log)
            #expect(XUnit(reports: [written]).modules["LibTests"]?.tests == 3)
            #expect(XUnit(reports: [written]).modules["LibTests"]?.skipped == 1)
            #expect(XUnit.outcomes(in: [written]) == ["LibTests.Lib/testRuns": true, "LibTests.Other/testSkips": true])
        }

        @Test func `a log without a skipped test leaves the report as it is`() {
            #expect(XUnit.skipping(in: Self.report, log: "Test Case 'Lib.testRuns' passed (0.1 seconds)") == Self.report)
        }
    }

    extension `Fleet.Sweep.XUnit.skipping Tests` {
        @Test func `a report that breaks off, or names a test without a class, is written on as it is`() {
            let log = "Test Case 'free' skipped (0.1 seconds)"
            let report = "<testcase classname=\"\" name=\"a\"></testcase><testcase classname=\"b\""
            #expect(XUnit.skipping(in: report, log: log) == report)
        }

        @Test func `an element that ends itself gets no skip inside`() {
            let report = "<testcase classname=\"M.A\" name=\"a\" /><testcase classname=\"M.A\" name=\"b\"></testcase>"
            let log = "Test Case 'A.a' skipped (0.1 seconds)\nTest Case 'A.b' skipped (0.1 seconds)"
            #expect(XUnit.skipping(in: report, log: log) == "<testcase classname=\"M.A\" name=\"a\" /><testcase classname=\"M.A\" name=\"b\"><skipped /></testcase>")
        }
    }
#endif
