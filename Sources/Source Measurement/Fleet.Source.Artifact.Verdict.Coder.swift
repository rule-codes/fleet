#if Command
    extension Fleet.Source.Artifact.Verdict {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("status", JSON.String()),
                JSON.Member(
                    "reasons",
                    JSON.Optional(JSON.Array(Fleet::Fleet.Source.Reason.coder), nulls: .omitted),
                    absent: .some(nil)
                )
            )

            package init() {}
        }
    }

    extension Fleet.Source.Artifact.Verdict.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Artifact.Verdict
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Artifact.Verdict {
            let (status, reasons) = try object.parse(&input)
            switch (status, reasons) {
            case ("clean", nil): return .clean
            case ("findings", let reasons?) where !reasons.isEmpty: return .findings(reasons)
            case ("unmeasured", let reasons?) where !reasons.isEmpty: return .unmeasured(reasons)
            default: throw .typeMismatch(expected: "artifact verdict", got: status)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Artifact.Verdict,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .clean: try object.serialize(("clean", nil), into: &buffer)
            case .findings(let reasons): try object.serialize(("findings", reasons), into: &buffer)
            case .unmeasured(let reasons): try object.serialize(("unmeasured", reasons), into: &buffer)
            }
        }
    }
#endif
