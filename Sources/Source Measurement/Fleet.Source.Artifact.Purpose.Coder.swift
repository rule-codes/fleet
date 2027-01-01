#if Command
    extension Fleet.Source.Artifact.Purpose {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("role", JSON.String()),
                JSON.Member(
                    "control",
                    JSON.Optional(Fleet::Fleet.Source.Artifact.Purpose.Control.coder, nulls: .omitted),
                    absent: .some(nil)
                )
            )

            package init() {}
        }
    }

    extension Fleet.Source.Artifact.Purpose.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Artifact.Purpose
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Artifact.Purpose {
            let (role, control) = try object.parse(&input)
            switch (role, control) {
            case ("governed-source", nil): return .governedSource
            case ("generated-policy", nil): return .generatedPolicy
            case ("control", let control?): return .control(control)
            default: throw .typeMismatch(expected: "artifact purpose", got: role)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Artifact.Purpose,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .governedSource: try object.serialize(("governed-source", nil), into: &buffer)
            case .generatedPolicy: try object.serialize(("generated-policy", nil), into: &buffer)
            case .control(let control): try object.serialize(("control", control), into: &buffer)
            }
        }
    }
#endif
