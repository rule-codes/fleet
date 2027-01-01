#if Command
    package import JSON

    extension Fleet.Source.Measurement {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("engine", Fleet.Source.Engine.ID.coder),
                JSON.Member("subject", Fleet.Source.Subject.coder),
                JSON.Member("activeRules", JSON.Array(Fleet.Source.Check.ID.coder)),
                JSON.Member("applicableRules", JSON.Array(Fleet.Source.Check.ID.coder)),
                JSON.Member("files", JSON.Array(JSON.String())),
                JSON.Member("observations", JSON.Array(Fleet.Source.Check.Observation.coder)),
                JSON.Member("suppressions", JSON.Array(Fleet.Source.Finding.coder)),
                JSON.Member("repairs", JSON.Array(Fleet.Source.Repair.Evidence.coder)),
                JSON.Member("controls", JSON.Array(Fleet.Source.Check.Control.Evidence.coder)),
                JSON.Member("verdict", Fleet.Source.Measurement.Verdict.coder)
            )

            package init() {}
        }
    }

    extension Fleet.Source.Measurement.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet.Source.Measurement
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet.Source.Measurement {
            let output = try object.parse(&input)
            return Fleet.Source.Measurement(
                engine: output.0,
                subject: output.1,
                rules: .init(active: output.2, applicable: output.3),
                files: output.4,
                observations: output.5,
                suppressions: output.6,
                repairs: output.7,
                controls: output.8,
                verdict: output.9
            )
        }

        package func serialize(
            _ output: borrowing Fleet.Source.Measurement,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            let measurement = copy output
            try object.serialize(
                (
                    measurement.engine,
                    measurement.subject,
                    measurement.rules.active,
                    measurement.rules.applicable,
                    measurement.files,
                    measurement.observations,
                    measurement.suppressions,
                    measurement.repairs,
                    measurement.controls,
                    measurement.verdict
                ),
                into: &buffer
            )
        }
    }
#endif
