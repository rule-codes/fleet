#if Command
    extension Fleet.Source.Repair.Evidence.Disposition: JSON.Coded {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("status", JSON.String()),
                JSON.Member(
                    "edits",
                    JSON.Optional(JSON.Array(Edit()), nulls: .omitted),
                    absent: .some(nil)
                ),
                JSON.Member(
                    "reason",
                    JSON.Optional(Fleet::Fleet.Source.Reason.coder, nulls: .omitted),
                    absent: .some(nil)
                )
            )

            package init() {}
        }

        package static var coder: Coder { Coder() }
    }

    extension Fleet.Source.Repair.Evidence.Disposition.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Repair.Evidence.Disposition
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(
            _ input: inout JSON.Span.Stream
        ) throws(JSON.Error) -> Fleet::Fleet.Source.Repair.Evidence.Disposition {
            let (status, edits, reason) = try object.parse(&input)
            switch (status, edits, reason) {
            case ("unchanged", nil, nil): return .unchanged
            case ("edits", let edits?, nil): return .edits(edits)
            case ("refused", nil, let reason?): return .refused(reason)
            default: throw .typeMismatch(expected: "repair disposition", got: status)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Repair.Evidence.Disposition,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .unchanged: try object.serialize(("unchanged", nil, nil), into: &buffer)
            case .edits(let edits): try object.serialize(("edits", edits, nil), into: &buffer)
            case .refused(let reason): try object.serialize(("refused", nil, reason), into: &buffer)
            }
        }
    }
#endif
