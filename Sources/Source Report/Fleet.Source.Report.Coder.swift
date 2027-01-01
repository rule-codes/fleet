#if Command
    extension Fleet.Source.Report {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("schema", JSON.Number<Swift.Int>()),
                JSON.Member("scope", Fleet::Fleet.Source.Report.Scope.coder),
                JSON.Member("profile", Fleet::Fleet.Source.Profile.Digest.coder),
                JSON.Member("commitment", Fleet::Fleet.Source.Report.Commitment.coder),
                JSON.Member("subjects", JSON.Array(Fleet::Fleet.Source.Subject.coder)),
                JSON.Member("references", JSON.Array(Fleet::Fleet.Source.Reason.coder)),
                JSON.Member("measurements", JSON.Array(Fleet::Fleet.Source.Measurement.coder)),
                JSON.Member("artifactEvidence", JSON.Array(Fleet::Fleet.Source.Artifact.Evidence.coder)),
                JSON.Member("controlEvidence", JSON.Array(Fleet::Fleet.Source.Check.Control.Evidence.coder))
            )

            package init() {}
        }
    }

    extension Fleet.Source.Report.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Report
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Report {
            let output = try object.parse(&input)
            guard output.0 == Fleet::Fleet.Source.Report.schema else {
                throw .typeMismatch(expected: "source report schema 10", got: "other schema")
            }
            return Fleet::Fleet.Source.Report(
                scope: output.1,
                profile: output.2,
                commitment: output.3,
                subjects: output.4,
                references: output.5,
                measurements: output.6,
                artifacts: output.7,
                controls: output.8
            )
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Report,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            let report = copy output
            try object.serialize(
                (
                    Fleet::Fleet.Source.Report.schema,
                    report.scope,
                    report.profile,
                    report.commitment,
                    report.subjects,
                    report.references,
                    report.measurements,
                    report.artifacts,
                    report.controls
                ),
                into: &buffer
            )
        }
    }
#endif
