#if Command
    extension Fleet.Source.Artifact.Purpose.Control.Expectation {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("status", JSON.String()),
                JSON.Member("count", JSON.Optional(JSON.Number<Swift.Int>(), nulls: .omitted), absent: .some(nil))
            )

            package init() {}
        }
    }

    extension Fleet.Source.Artifact.Purpose.Control.Expectation.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Artifact.Purpose.Control.Expectation
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(
            _ input: inout JSON.Span.Stream
        ) throws(JSON.Error) -> Fleet::Fleet.Source.Artifact.Purpose.Control.Expectation {
            let (status, count) = try object.parse(&input)
            switch (status, count) {
            case ("clean", nil): return .clean
            case ("findings", let count?): return .findings(count)
            default: throw .typeMismatch(expected: "control expectation", got: status)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Artifact.Purpose.Control.Expectation,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .clean: try object.serialize(("clean", nil), into: &buffer)
            case .findings(let count): try object.serialize(("findings", count), into: &buffer)
            }
        }
    }
#endif
