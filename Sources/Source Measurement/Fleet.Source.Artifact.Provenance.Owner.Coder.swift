#if Command
    extension Fleet.Source.Artifact.Provenance.Owner {
        package struct Coder: JSON.Coding {
            package init() {}
        }
    }

    extension Fleet.Source.Artifact.Provenance.Owner.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Artifact.Provenance.Owner
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { .string }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Artifact.Provenance.Owner {
            Fleet::Fleet.Source.Artifact.Provenance.Owner(try JSON.String().parse(&input))
        }

        package func serialize(_ output: borrowing Fleet::Fleet.Source.Artifact.Provenance.Owner, into buffer: inout Buffer) throws(JSON.Error) {
            try JSON.String().serialize(output.identity, into: &buffer)
        }
    }
#endif
