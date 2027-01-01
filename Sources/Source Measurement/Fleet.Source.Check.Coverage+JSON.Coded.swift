#if Command
    extension Fleet.Source.Check.Coverage: JSON.Coded {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("status", JSON.String()),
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

    extension Fleet.Source.Check.Coverage.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Check.Coverage
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Check.Coverage {
            let (status, reason) = try object.parse(&input)
            switch (status, reason) {
            case ("measured", nil): return .measured
            case ("unmeasured", let reason?): return .unmeasured(reason)
            default: throw .typeMismatch(expected: "coverage status", got: status)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Check.Coverage,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .measured: try object.serialize(("measured", nil), into: &buffer)
            case .unmeasured(let reason): try object.serialize(("unmeasured", reason), into: &buffer)
            }
        }
    }
#endif
