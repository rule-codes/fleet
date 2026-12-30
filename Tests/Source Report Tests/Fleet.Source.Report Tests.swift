#if Command
    import JSON
    import Source_Measurement
    import Source_Report
    import Testing

    extension Fleet.Source.Report {
        @Suite struct Test {
            static let unmeasured = Fleet::Fleet.Source.Reason(code: "gone", detail: "no tool")

            static let mixed: Fixture = {
                var fixture = Fixture()
                let other = Fixture.subject([], identity: "bakery")
                fixture.scope = .partial
                fixture.references = [Fixture.reason, .init(code: "code", detail: "a detail")]
                fixture.subjects = [Fixture.shop, other]
                fixture.measurements = [
                    Fixture.measurement(verdict: .findings([Fixture.finding(), Fixture.finding(line: 4)])),
                    Fixture.measurement(engine: Fixture.policy, verdict: .notRequested),
                    Fixture.measurement(engine: Fixture.policy, subject: other, verdict: .unmeasured([unmeasured, Fixture.reason])),
                    Fixture.measurement(subject: other),
                ]
                fixture.artifacts = [
                    Fixture.evidence(.unmeasured([unmeasured]), predicate: Fixture.order),
                    Fixture.evidence(.clean),
                    Fixture.evidence(.findings([Fixture.reason, unmeasured]), predicate: Fixture.length),
                ]
                return fixture
            }()

            @Test func `the text names each subject, measurement and file in order`() {
                #expect(
                    Self.mixed.report.human == """
                        source profile 33
                        scope: partial
                        subjects: 2
                        UNMEASURED reference code: a detail
                        UNMEASURED reference code: detail
                        CLEAN bakery lint
                        UNMEASURED bakery policy gone: no tool
                        UNMEASURED bakery policy code: detail
                        FINDINGS shop lint 2
                        NOT REQUESTED shop policy
                        FINDINGS shop lint:length lint.yml 2
                        UNMEASURED shop lint:order lint.yml gone: no tool
                        CLEAN shop policy:settings lint.yml

                        """
                )
            }

            @Test func `a report read back from its JSON is the same report`() throws {
                let text = try Fleet::Fleet.Source.Report.serialize(Self.mixed.report).serialize()
                let read = try Fleet::Fleet.Source.Report(jsonString: text)
                #expect(try Fleet::Fleet.Source.Report.serialize(read).serialize() == text)
                #expect(read.commitment == Self.mixed.commitment)
                #expect(read.human == Self.mixed.report.human)
            }

            @Test func `a report of another schema is not read`() throws {
                let text = try Fleet::Fleet.Source.Report.serialize(Self.mixed.report).serialize()
                let older = text.replacing("\"schema\":10", with: "\"schema\":9")
                #expect(older != text)
                #expect(throws: JSON.Error.self) { try Fleet::Fleet.Source.Report(jsonString: older) }
            }

            @Test func `an error is a finding of a rule, a file or a control, and a warning is none`() {
                #expect(!Fixture().report.errors)
                var warned = Fixture()
                warned.measurements = [Fixture.measurement(verdict: .findings([Fixture.finding(isWarning: true)]))]
                #expect(!warned.report.errors)
                var found = Fixture()
                found.measurements = [Fixture.measurement(verdict: .findings([Fixture.finding(isWarning: true), Fixture.finding()]))]
                #expect(found.report.errors)
                var differing = Fixture()
                differing.artifacts = [Fixture.evidence(.findings([Fixture.reason]))]
                #expect(differing.report.errors)
                var missed = Fixture()
                missed.controls[0] = Fixture.proof("long line", Fixture.length, .findings(2), actual: 1, .findings([Fixture.reason]))
                #expect(missed.report.errors)
            }

            @Test func `the controls of a report are in order of engine, rule and name`() {
                var fixture = Fixture()
                fixture.controls = Fixture.controls.reversed() + [Fixture.proof("a", Fixture.settings, .clean, actual: 0)]
                #expect(fixture.report.controls.map(\.identity) == ["long line", "short line", "unordered", "a"])
            }

            @Test func `the shape of a report names its members in order`() {
                guard case .object(let members) = Fleet::Fleet.Source.Report.coder.shape.unnamed else {
                    Issue.record("a report is an object")
                    return
                }
                #expect(
                    members.map(\.key) == [
                        "schema", "scope", "profile", "commitment", "subjects", "references", "measurements", "artifactEvidence", "controlEvidence",
                    ]
                )
            }
        }
    }
#endif
