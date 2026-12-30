#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Alarm Tests` {
        let alarm = Fleet.Sweep.Alarm(check: "windows", run: "https://example.org/runs/2", now: "2026-12-24T01:00:00Z")

        @Test func `a later run keeps since when the check has not measured`() {
            let first = Fleet.Sweep.Alarm(check: "windows", run: "https://example.org/runs/1", now: "2026-12-23T01:00:00Z").body(reason: "it is green", earlier: nil)
            let later = alarm.body(reason: "it has no result", earlier: first)
            #expect(later.contains("Not measured since: 2026-12-23T01:00:00Z"))
            #expect(later.contains("https://example.org/runs/2"))
            #expect(!later.contains("https://example.org/runs/1"))
        }

        @Test func `only the open issue of this check is found`() throws {
            let issues = try JSON.parse(
                #"[{"number":1,"title":"The linux check of the sweep does not measure","body":"a"},{"number":2,"title":"The windows check of the sweep does not measure","body":"b"}]"#
            )
            #expect(alarm.open(issues: issues)?.number == 2)
            #expect(alarm.open(issues: try JSON.parse("[]")) == nil)
        }

        @Test func `a red build has its own issue, which keeps since when it is red`() {
            let red = Fleet.Sweep.Alarm(check: "Android", run: "https://example.org/runs/2", now: "2026-12-24T01:00:00Z", red: true)
            #expect(red.title == "The Android build is red")
            let first = Fleet.Sweep.Alarm(check: "Android", run: "https://example.org/runs/1", now: "2026-12-23T01:00:00Z", red: true)
                .body(reason: "json", earlier: nil)
            let later = red.body(reason: "parser", earlier: first)
            #expect(later.contains("Red since: 2026-12-23T01:00:00Z"))
            #expect(later.contains("parser"))
            #expect(red.measured == "This run built green: https://example.org/runs/2")
        }

        @Test func `the machine and the check have an issue each`() throws {
            let machine = Fleet.Sweep.Alarm(check: "windows", run: "https://example.org/runs/2", now: "2026-12-24T01:00:00Z", machine: true)
            #expect(machine.title != alarm.title)
            let issues = JSON.array([.object([("number", .number(3)), ("title", .string(alarm.title)), ("body", .string(""))])])
            #expect(machine.open(issues: issues) == nil)
        }

        @Test func `an issue without a number, and issues that are no list, are not found`() throws {
            #expect(alarm.open(issues: .null) == nil)
            #expect(alarm.open(issues: try JSON.parse(#"[{"title":"The windows check of the sweep does not measure"}]"#)) == nil)
        }

        @Test func `a failure of the machine says that the package stays owed`() {
            let machine = Fleet.Sweep.Alarm(check: "windows", run: "r/2", now: "then", machine: true)
            #expect(machine.title == "The machine or the network fails the windows check of the sweep")
            let body = machine.body(reason: "no disk", earlier: nil)
            #expect(body.hasPrefix("The machine or the network failed three times in a row while the windows check of the sweep measured a package."))
            #expect(body.contains("Not measured since: then\n"))
            #expect(body.contains("Reason: no disk\n"))
            #expect(alarm.body(reason: "no result", earlier: nil).hasPrefix("The windows check of the sweep has not measured."))
            #expect(machine.measured == "This run measured again: r/2")
        }
    }
#endif
