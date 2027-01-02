#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Answers {
        @Suite(.instance) struct Test {
            static let checks = #"[{"repository":"rule-codes/pair","kind":"linux","head":"22","state":"green"}]"#

            @Test(arguments: [checks, #"{"checks":\#(checks)}"#])
            func `an answer that its command can read answers, with the time of its run`(_ text: Swift.String) {
                let row = Fleet.Application.Answers.row(.checks, answer: text + "\n" + #"{"run":{"id":1,"at":1000}}"#, said: "", repository: "rule-codes/pair")
                #expect(row == .init(name: "checks", at: 1000))
                #expect(row.line(at: 1000 + 600) == "answers\tchecks\t10 minutes old")
                #expect(row.line(at: 1000 + 10_800) == "answers\tchecks\t3 hours old")
            }

            @Test func `an answer in another form, an empty one and one that does not come are no answers`() {
                func fault(_ question: Question, _ text: Swift.String?) -> Swift.String? {
                    Fleet.Application.Answers.row(question, answer: text, said: "curl ended 22", repository: "rule-codes/pair").fault
                }
                #expect(fault(.checks, nil) == "curl ended 22")
                #expect(fault(.checks, "[]\n") != nil)
                #expect(fault(.checks, "<!doctype html>\n") != nil)
                #expect(fault(.placement, #"{"placement":[]}"# + "\n") != nil)
                #expect(fault(.guidance, "{}\n") != nil)
                #expect(fault(.traits, "[]\n") == nil)
            }

            @Test func `an interface gives its own time`() {
                let text = #"{"head":"22","at":500,"symbols":[{"module":"Pair","kind":"struct","name":"Pair"}]}"#
                #expect(Fleet.Application.Answers.row(.interface, answer: text + "\n", said: "", repository: "rule-codes/pair").at == 500)
            }

            @Test func `a readiness row without the field ready is ready when it states that nothing is missing`() throws {
                let readiness = try Fleet.Application.Tag.Readiness(
                    #"[{"repository":"rule-codes/pair","head":"22","missing":[]},{"repository":"rule-codes/either","head":"11"}]"#
                )
                #expect(readiness.missing("pair", at: "22").isEmpty)
                #expect(readiness.missing("either", at: "11") == ["census: not ready"])
            }

            @Test func `an age is told in minutes up to two hours, and a time to come or before 1970 is no age`() {
                func line(at moment: Swift.Int?, now: Swift.Int) -> Swift.String { Row(name: "roles", at: moment).line(at: now) }
                #expect(line(at: 0, now: 119 * 60) == "answers\troles\t119 minutes old")
                #expect(line(at: 0, now: 120 * 60) == "answers\troles\t2 hours old")
                #expect(line(at: 100, now: 10) == "answers\troles\t0 minutes old")
                #expect(line(at: nil, now: 10) == "answers\troles")
                #expect(line(at: .min, now: 10) == "answers\troles")
                #expect(Row(name: "roles", fault: "curl ended 22", at: 5).line(at: 10) == "no answer\troles\tcurl ended 22")
            }

            @Test(arguments: Question.allCases)
            func `each answer in its right form can be read, and one that holds nothing is a fault`(_ question: Question) {
                let answers: (right: Swift.String, empty: Swift.String?) =
                    switch question {
                    case .guidance: (#"{"release":"host 1","parts":[],"past":0}"#, "{}")
                    case .placement: (#"{"placement":[{"repository":"rule-codes/pair","class":"atom"}]}"#, #"{"placement":[]}"#)
                    case .roles: (#"{"roles":[{"role":"locks","holder":"rule-codes/pair"}]}"#, #"{"roles":[]}"#)
                    case .checks: (Self.checks, "[]")
                    case .readiness: (#"[{"repository":"rule-codes/pair","missing":[]}]"#, "[]")
                    case .traits: ("[]", nil)
                    case .interface: (#"{"symbols":[{"module":"Pair","kind":"struct","name":"Pair"}]}"#, #"{"symbols":[]}"#)
                    }
                func fault(_ text: Swift.String) -> Swift.String? {
                    Fleet.Application.Answers.row(question, answer: text + "\n", said: "", repository: "rule-codes/pair").fault
                }
                #expect(fault(answers.right) == nil)
                if let empty = answers.empty { #expect(fault(empty)?.hasPrefix("it cannot be read: ") == true) }
                #expect(Fleet.Application.Answers.row(.guidance, answer: answers.right, said: "", repository: "pair").fault?.contains("pair is no owner/name") ?? (question != .guidance))
            }

            @Test func `an answer without a time answers all the same`() {
                #expect(Fleet.Application.Answers.moment("not json") == nil)
                #expect(Fleet.Application.Answers.moment("{}") == nil)
                #expect(Fleet.Application.Answers.moment(#"{"at":7}"#) == 7)
            }

            #if !os(Windows)
                static let curl = """
                    for last; do :; done
                    case "$last" in
                      */guidance.json*) echo '{"release":"host 1","parts":[],"past":0}';;
                      */placement.json) echo '{"placement":[{"repository":"rule-codes/pair","class":"atom"}]}';;
                      */roles.json) echo '{"roles":[{"role":"locks","holder":"rule-codes/pair"}]}';;
                      */checks.json) echo '[{"repository":"rule-codes/pair","kind":"linux","head":"22","state":"green"}]';;
                      */ready.json) echo '[{"repository":"rule-codes/pair","missing":[]}]';;
                      */traits.json*) echo '[]';;
                      */interface.json) echo '{"symbols":[{"module":"Pair","kind":"struct","name":"Pair"}]}';;
                    esac
                    """

                @Test(.hang)
                func `every answer is asked of the host, for the package named`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("curl", Self.curl)
                    let ended = try await stage.run("answers", "--host", "https://host", "--repository", "rule-codes/pair", "--without-lint")
                    #expect(ended.out == Question.allCases.map { "answers\t\($0.rawValue)\n" }.joined())
                    let asked = try stage.calls.compactMap { $0.split(separator: " ").last.map(Swift.String.init) }
                    #expect(
                        asked == [
                            "https://host/guidance.json?repository=rule-codes/pair&kind=source",
                            "https://host/repositories/placement.json",
                            "https://host/repositories/roles.json",
                            "https://host/repositories/checks.json",
                            "https://host/repositories/ready.json",
                            "https://host/repositories/traits.json?repository=rule-codes/pair",
                            "https://host/packages/rule-codes/pair/interface.json",
                        ]
                    )
                }

                @Test(.hang)
                func `the lint measures when it ends with 0 or 1, and what does not answer is counted and named`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("curl", Self.curl)
                    try stage.tool("rule", "exit 1")
                    let measured = try await stage.run("answers", "--repository", "rule-codes/pair", "--rule", "rule")
                    #expect(measured.out.hasPrefix("answers\tlint\nanswers\tguidance\n"))
                    #expect(try stage.calls.contains("rule codes lint"))
                    try stage.tool("rule", "echo building; echo 'no toolchain' >&2; exit 2")
                    try stage.tool("curl", "echo 'curl: (22) 404' >&2; exit 22")
                    let failed = try await stage.run("answers", "--rule", "rule", exit: 1)
                    #expect(failed.out.hasPrefix("no answer\tlint\tit does not measure: building\nno answer\tguidance\tcurl ended "))
                    #expect(failed.err == "rule codes answers: 8 of 8 do not answer: lint, guidance, placement, roles, checks, readiness, traits, interface\n")
                    try stage.tool("rule", "exit 3")
                    let silent = try await stage.run("answers", "--rule", "rule", exit: 1)
                    #expect(silent.out.hasPrefix("no answer\tlint\tit does not measure: it ended with 3\n"))
                }
            #endif
        }
    }
#endif
