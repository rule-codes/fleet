#if Command
    extension Fleet.Source.Artifact.Digest {
        package struct Coder: JSON.Coding {
            package init() {}
        }
    }

    extension Fleet.Source.Artifact.Digest.Coder {
        package var shape: JSON.Shape { .string }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Artifact.Digest {
            Fleet::Fleet.Source.Artifact.Digest(try JSON.String().parse(&input))
        }

        package func serialize(_ output: borrowing Fleet::Fleet.Source.Artifact.Digest, into buffer: inout [Swift.UInt8]) throws(JSON.Error) {
            try JSON.String().serialize(output.hex, into: &buffer)
        }
    }
#endif
