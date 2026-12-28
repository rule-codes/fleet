#if Command
    import Fleet
    import Fleet_Fork
    import Fleet_Sweep
    import Testing

    @Suite struct `Fleet.Fork.Oracle.Apart Tests` {
        typealias Oracle = Fleet.Fork.Oracle

        let tests = (1...9).map { "ATests.New/t\($0)()" }

        static func ran(_ part: Oracle.Listing, ending: Swift.Set<Swift.String>) -> (reports: [Swift.String], trap: Swift.String?) {
            guard ending.isDisjoint(with: part.tests) else { return ([], "Fatal error: Index out of range") }
            let cases = part.tests.map { "<testcase classname=\"ATests.New\" name=\"\($0.dropFirst("ATests.New/".count))\" time=\"0.1\"/>" }
            return (["<testsuites>\(cases.joined())</testsuites>"], nil)
        }

        @Test func `a test that ends its process stands alone at the end, and every other test gives its result`() {
            var apart = Oracle.Apart(missing: .init(tests: tests))
            while let part = apart.next {
                let (reports, trap) = Self.ran(part, ending: ["ATests.New/t3()", "ATests.New/t8()"])
                apart.take(reports: reports, trap: trap)
            }
            let message = "it ends the process of the tests: Fatal error: Index out of range"
            #expect(
                apart.ended == [
                    .init(suite: "ATests.New", name: "t3()", message: message), .init(suite: "ATests.New", name: "t8()", message: message),
                ]
            )
            #expect(Fleet.Sweep.XUnit.tests(in: apart.reports) == Swift.Set(tests).subtracting(["ATests.New/t3()", "ATests.New/t8()"]))
            #expect(apart.gaps(trap: "Fatal error").isEmpty)
            #expect(Oracle.Count(reports: apart.reports, ended: apart.ended, upstream: ["ATests"]).upstream == 9)
        }

        @Test func `a run that lost tests of which none ends its process apart is a gap`() {
            var apart = Oracle.Apart(missing: .init(tests: tests))
            while let part = apart.next {
                let (reports, trap) = Self.ran(part, ending: [])
                apart.take(reports: reports, trap: trap)
            }
            #expect(apart.ended.isEmpty)
            #expect(apart.gaps(trap: "Fatal error") == [.init(kind: .run, message: "the run lost tests that end well when they run apart: Fatal error")])
        }

        @Test func `tests that are left when the runs are used up are a gap that names them`() {
            var apart = Oracle.Apart(missing: .init(tests: ["ATests.New/t1()", "ATests.New/t2()"]), runs: 2)
            while let part = apart.next {
                let (reports, trap) = Self.ran(part, ending: ["ATests.New/t1()", "ATests.New/t2()"])
                apart.take(reports: reports, trap: trap)
            }
            #expect(apart.gaps(trap: "Fatal error") == [.init(kind: .run, message: "1 tests gave no result: ATests.New/t2()")])
        }

        @Test func `a test whose process ends before it does stands in ended, although a later run of the stream ends`() {
            let id = "ATests.New/t1()/T.swift:3:4"
            let events = [
                #"{"kind":"test","payload":{"id":"\#(id)","kind":"function","name":"t1()"},"version":0}"#,
                #"{"kind":"event","payload":{"kind":"runStarted"},"version":0}"#,
                #"{"kind":"event","payload":{"instant":{"absolute":1},"kind":"testStarted","testID":"\#(id)"},"version":0}"#,
                #"{"kind":"event","payload":{"kind":"runStarted"},"version":0}"#,
                #"{"kind":"event","payload":{"kind":"runEnded"},"version":0}"#,
            ].joined(separator: "\n")
            var apart = Oracle.Apart(missing: .init(tests: ["ATests.New/t1()"]))
            apart.take(reports: Fleet.Sweep.XUnit.report(of: events).map { [$0] } ?? [], trap: "Fatal error")
            #expect(apart.ended == [.init(suite: "ATests.New", name: "t1()", message: "it ends the process of the tests: Fatal error")])
        }

        @Test func `a run that lost no test needs no other run`() {
            let apart = Oracle.Apart(missing: .init(tests: []))
            #expect(apart.next == nil)
            #expect(apart.gaps(trap: "").isEmpty)
        }
    }
#endif
