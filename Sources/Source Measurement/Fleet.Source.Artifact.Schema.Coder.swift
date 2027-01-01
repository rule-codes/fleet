#if Command
    extension Fleet.Source.Artifact.Schema {
        package struct Coder: JSON.Coding {
            package init() {}
        }
    }

    extension Fleet.Source.Artifact.Schema.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Artifact.Schema
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { .string }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Artifact.Schema {
            Fleet::Fleet.Source.Artifact.Schema(try JSON.String().parse(&input))
        }

        package func serialize(_ output: borrowing Fleet::Fleet.Source.Artifact.Schema, into buffer: inout Buffer) throws(JSON.Error) {
            try JSON.String().serialize(output.token, into: &buffer)
        }
    }
#endif
