#if Command
    import Fleet
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.XUnit.report Tests` {
        typealias XUnit = Fleet.Sweep.XUnit

        static func test(_ name: Swift.String, in suite: Swift.String) -> Swift.String {
            #"{"kind":"test","payload":{"id":"\#(suite)/\#(name)/T.swift:3:4","kind":"function","name":"\#(name)"},"version":0}"#
        }

        static func event(_ kind: Swift.String, _ name: Swift.String, in suite: Swift.String, at instant: Swift.Double, _ more: Swift.String = "") -> Swift.String {
            #"{"kind":"event","payload":{\#(more)"instant":{"absolute":\#(instant)},"kind":"\#(kind)","testID":"\#(suite)/\#(name)/T.swift:3:4"},"version":0}"#
        }

        static func issue(known: Swift.Bool, symbol: Swift.String) -> Swift.String {
            #""issue":{"isKnown":\#(known)},"messages":[{"symbol":"\#(symbol)","text":"Expectation failed: a < \"b\" & c"},{"symbol":"details","text":"why"}],"#
        }

        static let ended = #"{"kind":"event","payload":{"instant":{"absolute":9},"kind":"runEnded","messages":[]},"version":0}"#

        static func run(_ name: Swift.String, in suite: Swift.String, issue: Swift.String? = nil) -> [Swift.String] {
            [test(name, in: suite), event("testStarted", name, in: suite, at: 1)]
                + (issue.map { [event("issueRecorded", name, in: suite, at: 2, $0)] } ?? [])
                + [event("testEnded", name, in: suite, at: 4)]
        }

        @Test(arguments: [
            (#"`swapped admits ~Copyable & ~Escapable left arm`()"#, "`swapped admits ~Copyable & ~Escapable left arm`()"),
            (#"`Carrier<Int> holds a value`()"#, "`Carrier<Int> holds a value`()"),
            (#"`says \"quoted\" here`()"#, #"`says "quoted" here`()"#),
            (#"`a/b of a bar`()"#, "`a/b of a bar`()"),
        ])
        func `a test whose name holds a character of XML is read as it is named`(written: Swift.String, name: Swift.String) throws {
            let events = (Self.run(written, in: "Either_Tests.Suite") + [Self.ended]).joined(separator: "\n")
            let report = try #require(XUnit.report(of: events))
            #expect(XUnit.outcomes(in: [report]) == ["Either_Tests.Suite/\(name)": true])
            #expect(XUnit(reports: [report]).modules == ["Either_Tests": .init(tests: 1, longest: 3)])
        }

        @Test func `a failed test with such a name stays failed, beside one that passed`() throws {
            let failed = Self.run("`a < b & c`()", in: "A.Suite", issue: Self.issue(known: false, symbol: "fail"))
            let events = (failed + Self.run("plain()", in: "A.Suite") + [Self.ended]).joined(separator: "\n")
            let report = try #require(XUnit.report(of: events))
            #expect(XUnit.outcomes(in: [report]) == ["A.Suite/`a < b & c`()": false, "A.Suite/plain()": true])
            #expect(XUnit.failures(in: [report]) == [.init(suite: "A.Suite", name: "`a < b & c`()", message: #"Expectation failed: a < "b" & c why"#)])
            #expect(XUnit(reports: [report]).modules["A"] == .init(tests: 2, failed: 1, longest: 3))
        }

        @Test func `a known issue and a warning are no failure`() throws {
            let known = Self.run("known()", in: "A.Suite", issue: Self.issue(known: true, symbol: "passWithKnownIssue"))
            let warned = Self.run("warned()", in: "A.Suite", issue: Self.issue(known: false, symbol: "warning"))
            let report = try #require(XUnit.report(of: (known + warned + [Self.ended]).joined(separator: "\n")))
            #expect(XUnit.outcomes(in: [report]) == ["A.Suite/known()": true, "A.Suite/warned()": true])
        }

        static func skipped(_ said: Swift.String) -> Swift.String {
            [
                test("off()", in: "A.Suite"),
                event("testSkipped", "off()", in: "A.Suite", at: 1, #""messages":[{"symbol":"skip","text":"\#(said)"}],"#),
                ended,
            ].joined(separator: "\n")
        }

        @Test func `a skipped test is skipped, with its comment`() throws {
            let report = try #require(XUnit.report(of: Self.skipped(#"Test off() skipped: \"not <here>\""#)))
            #expect(XUnit(reports: [report]).modules == ["A": .init(tests: 1, skipped: 1)])
            #expect(Fleet.Sweep.Unpassed.tests(log: "", reports: [report]) == [.init(test: "A.Suite/off()", outcome: .skipped, reason: "not <here>")])
        }

        @Test func `a skipped test without a comment has no reason`() throws {
            let report = try #require(XUnit.report(of: Self.skipped("Test off() skipped.")))
            #expect(Fleet.Sweep.Unpassed.tests(log: "", reports: [report]).map(\.reason) == [nil])
        }

        @Test func `a test outside a suite belongs to its module`() throws {
            let events = """
                {"kind":"test","payload":{"id":"A.free()/T.swift:9:2","kind":"function","name":"free()"},"version":0}
                {"kind":"event","payload":{"instant":{"absolute":1},"kind":"testStarted","testID":"A.free()/T.swift:9:2"},"version":0}
                {"kind":"event","payload":{"instant":{"absolute":1.5},"kind":"testEnded","testID":"A.free()/T.swift:9:2"},"version":0}
                {"kind":"event","payload":{"instant":{"absolute":2},"kind":"runEnded","messages":[]},"version":0}
                """
            #expect(XUnit.outcomes(in: [try #require(XUnit.report(of: events))]) == ["A/free()": true])
        }

        @Test func `the runs of two products add up, and one that did not end gives nothing`() throws {
            let first = Self.run("a()", in: "A.Suite") + [Self.ended]
            let second = Self.run("b()", in: "B.Suite")
            #expect(XUnit.tests(in: [try #require(XUnit.report(of: (first + second).joined(separator: "\n")))]) == ["A.Suite/a()"])
            #expect(XUnit.tests(in: [try #require(XUnit.report(of: (first + second + [Self.ended]).joined(separator: "\n")))]) == ["A.Suite/a()", "B.Suite/b()"])
        }

        @Test func `a test whose process ended before it did gives no result, although a later run ends`() throws {
            let lost = [
                Self.test("lost()", in: "A.Suite"),
                Self.test("noted()", in: "A.Suite"),
                Self.test("kept()", in: "A.Suite"),
                Self.event("testStarted", "kept()", in: "A.Suite", at: 1),
                Self.event("testEnded", "kept()", in: "A.Suite", at: 2),
                Self.event("testStarted", "noted()", in: "A.Suite", at: 2),
                Self.event("issueRecorded", "noted()", in: "A.Suite", at: 3, Self.issue(known: false, symbol: "fail")),
                Self.event("testStarted", "lost()", in: "A.Suite", at: 3),
            ]
            let events = (lost + Self.run("b()", in: "B.Suite") + [Self.ended]).joined(separator: "\n")
            let report = try #require(XUnit.report(of: events))
            #expect(XUnit.tests(in: [report]) == ["A.Suite/kept()", "B.Suite/b()"])
        }

        @Test func `a stream that is empty or cut within a line gives no report`() {
            let events = (Self.run("a()", in: "A.Suite") + [Self.ended]).joined(separator: "\n")
            #expect(XUnit.report(of: "") == nil)
            #expect(XUnit.report(of: events + "\n{\"kind\":\"ev") == nil)
        }
    }
#endif

#if Command
    extension `Fleet.Sweep.XUnit.report Tests` {
        @Test func `XCTest's results, which no event holds, are read from the log under their listed names`() throws {
            let listed = ["Lens_Tests.LensTests/testA", "Lens_Tests.LensTests/testB", "Lens_Tests.LensTests/testC", "Lens_Tests.LensTests/testD"]
            let log = """
                Test Case '-[Lens_Tests.LensTests testA]' started.
                Test Case '-[Lens_Tests.LensTests testA]' passed (0.001 seconds).
                Test Case '-[Lens_Tests.LensTests testB]' started.
                /x/LensTests.swift:3: error: -[Lens_Tests.LensTests testB] : XCTAssertEqual failed: ("1") is not equal to ("2")
                Test Case '-[Lens_Tests.LensTests testB]' failed (0.001 seconds).
                Test Case '-[Lens_Tests.LensTests testC]' started.
                Test Case '-[Lens_Tests.LensTests testC]' skipped (0.001 seconds).
                Test Case '-[Lens_Tests.LensTests testD]' started.
                """
            let report = try #require(XUnit.report(ofXCTest: log, listed: listed))
            #expect(
                XUnit.outcomes(in: [report]) == [
                    "Lens_Tests.LensTests/testA": true,
                    "Lens_Tests.LensTests/testB": false,
                    "Lens_Tests.LensTests/testD": false,
                ]
            )
            let counted = XUnit(reports: [report]).modules["Lens_Tests"]
            #expect(counted?.tests == 4)
            #expect(counted?.failed == 2)
            #expect(counted?.skipped == 1)
        }

        @Test func `a test run from a forwarding suite is read once under the listed name, and a name of two is left`() throws {
            let log = """
                Test Case 'LensTests.testA' started at 2026-12-26 07:00:00.000
                Test Case 'LensTests.testA' started at 2026-12-26 07:00:00.000
                Test Case 'LensTests.testA' passed (0.001 seconds)
                Test Case 'LensTests.testA' passed (0.001 seconds)
                """
            let report = try #require(XUnit.report(ofXCTest: log, listed: ["lens_composed.LensTests/testA"]))
            #expect(XUnit(reports: [report]).modules["lens_composed"]?.tests == 1)
            let two = ["a_composed.LensTests/testA", "b_composed.LensTests/testA"]
            #expect(XUnit.report(ofXCTest: log, listed: two) == nil)
        }
    }

    extension `Fleet.Sweep.XUnit.report Tests` {
        @Test(arguments: [("0.5", 1), ("0.4", 0), ("1e30", 0), ("inf", 0), ("nan", 0), ("a", 0)])
        func `a time counts in whole seconds, and one that is no such number does not`(time: Swift.String, longest: Swift.Int) {
            #expect(XUnit(reports: ["<testcase classname=\"A.B\" name=\"a\" time=\"\(time)\">"]).modules == ["A": .init(tests: 1, longest: longest)])
        }

        @Test func `modules can be given, and are none by default`() {
            #expect(XUnit().modules.isEmpty)
            #expect(XUnit(modules: ["A": .init(tests: 1)]).modules == ["A": .init(tests: 1)])
        }

        @Test func `a report that breaks off is read as far as it goes`() {
            var seen: [[Swift.String]] = []
            XUnit.elements(in: "a<b c=\"d>e<f g=\"h") { seen.append([Swift.String($0), Swift.String($1)]) }
            #expect(seen == [["<b c=\"d", "e<f g=\"h"], ["<f g=\"h", ""]])
            #expect(XUnit.attribute("g", in: "<f g=\"h") == "h")
        }

        @Test func `a reference is read once, and an unknown one stays`() {
            #expect(XUnit.plain("&amp;lt; &lt;a&gt; &quot;&apos;&#10;&amp; &b; &") == "&lt; <a> \"' & &b; &")
            #expect(XUnit.escaped("a<b>&\"\n") == "a&lt;b&gt;&amp;&quot;&#10;")
        }

        @Test func `an event of another kind, of an unknown test or out of order adds nothing`() throws {
            let suite = #"{"kind":"test","payload":{"id":"A.Suite","kind":"suite","name":"Suite"},"version":0}"#
            let events =
                [suite, Self.test("a()", in: "A.Suite"), Self.event("issueRecorded", "a()", in: "A.Suite", at: 0), Self.event("testStarted", "gone()", in: "A.Suite", at: 1)]
                + [
                    Self.event("testStarted", "a()", in: "A.Suite", at: 1), Self.event("testCaseStarted", "a()", in: "A.Suite", at: 1), Self.event("testEnded", "a()", in: "A.Suite", at: 2),
                    Self.ended,
                ]
            let report = try #require(XUnit.report(of: events.joined(separator: "\n")))
            #expect(XUnit.outcomes(in: [report]) == ["A.Suite/a()": true])
        }

        @Test(arguments: ["{broken", #"{"kind":"test","payload":{"id":"A.Suite/a()/T.swift:3:4","kind":"function","name":"b()"},"version":0}"#])
        func `events that cannot be read give no report`(line: Swift.String) {
            #expect(XUnit.report(of: line) == nil)
        }

        @Test func `a test that only ended was not run, and a skip or an issue without a word says none`() throws {
            let lines = [
                Self.test("a()", in: "A.Suite"), Self.test("b()", in: "A.Suite"), Self.test("c()", in: "A.Suite"), Self.event("testEnded", "a()", in: "A.Suite", at: 1),
                Self.event("testSkipped", "b()", in: "A.Suite", at: 1), Self.event("testStarted", "c()", in: "A.Suite", at: 1),
                Self.event("issueRecorded", "c()", in: "A.Suite", at: 1), Self.event("testEnded", "c()", in: "A.Suite", at: 1), Self.ended,
            ]
            let report = try #require(XUnit.report(of: lines.joined(separator: "\n")))
            #expect(XUnit.tests(in: [report]) == ["A.Suite/b()", "A.Suite/c()"])
            #expect(XUnit(reports: [report]).modules == ["A": .init(tests: 2, failed: 1, skipped: 1)])
        }

        @Test func `a log of XCTest gives each listed test its first reason, and one that did not end a failure`() throws {
            let log = """
                /a.swift:1: error: A.a : first & only
                /a.swift:2: error: A.a : second
                Test Case 'A.a' started at x
                Test Case 'A.a' failed (0.1 seconds)
                Test Case 'A.b' started at x
                Test Case 'A.b' failed (0.1 seconds)
                Test Case 'A.c' started at x
                Test Case 'A.d' started at x
                Test Case 'A.d' passed (0.1 seconds)
                Test Case 'free' started at x
                Test Case 'free' passed (0.1 seconds)
                Test Case 'A.unlisted' started at x
                """
            let report = try #require(XUnit.report(ofXCTest: log, listed: ["M.A/a", "M.A/b", "M.A/c", "M.A/d", "free"]))
            #expect(
                XUnit.failures(in: [report]).map { [$0.suite, $0.name, $0.message] } == [
                    ["M.A", "a", "first & only"], ["M.A", "b", "XCTest reports that it failed"], ["M.A", "c", "it did not end"],
                ]
            )
            #expect(XUnit.outcomes(in: [report]) == ["M.A/a": false, "M.A/b": false, "M.A/c": false, "M.A/d": true])
            #expect(XUnit.report(ofXCTest: log, listed: []) == nil)
        }
    }
#endif
