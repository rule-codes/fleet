#if Command
    extension Fleet.Source.Measurement.Verdict: JSON.Coded {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("state", JSON.String()),
                JSON.Member(
                    "findings",
                    JSON.Optional(JSON.Array(Fleet::Fleet.Source.Finding.coder), nulls: .omitted),
                    absent: .some(nil)
                ),
                JSON.Member(
                    "reasons",
                    JSON.Optional(JSON.Array(Fleet::Fleet.Source.Reason.coder), nulls: .omitted),
                    absent: .some(nil)
                )
            )

            package init() {}
        }

        package static var coder: Coder { Coder() }
    }

    extension Fleet.Source.Measurement.Verdict.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Measurement.Verdict
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Measurement.Verdict {
            let (state, findings, reasons) = try object.parse(&input)
            switch (state, findings, reasons) {
            case ("clean", nil, nil): return .clean
            case ("findings", let findings?, nil) where !findings.isEmpty: return .findings(findings)
            case ("unmeasured", nil, let reasons?) where !reasons.isEmpty: return .unmeasured(reasons)
            case ("not-requested", nil, nil): return .notRequested
            default: throw .typeMismatch(expected: "measurement verdict", got: state)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Measurement.Verdict,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .clean: try object.serialize(("clean", nil, nil), into: &buffer)
            case .findings(let findings): try object.serialize(("findings", findings, nil), into: &buffer)
            case .unmeasured(let reasons): try object.serialize(("unmeasured", nil, reasons), into: &buffer)
            case .notRequested: try object.serialize(("not-requested", nil, nil), into: &buffer)
            }
        }
    }
#endif
