#if Command
    extension Fleet.Source.Profile.Digest {
        package struct Coder: JSON.Coding {
            package init() {}
        }
    }

    extension Fleet.Source.Profile.Digest.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Profile.Digest
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { .string }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Profile.Digest {
            Fleet::Fleet.Source.Profile.Digest(try JSON.String().parse(&input))
        }

        package func serialize(_ output: borrowing Fleet::Fleet.Source.Profile.Digest, into buffer: inout Buffer) throws(JSON.Error) {
            try JSON.String().serialize(output.hex, into: &buffer)
        }
    }
#endif
