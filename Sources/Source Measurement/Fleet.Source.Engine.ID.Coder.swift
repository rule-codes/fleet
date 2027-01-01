#if Command
    extension Fleet.Source.Engine.ID {
        package struct Coder: JSON.Coding {
            package init() {}
        }
    }

    extension Fleet.Source.Engine.ID.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Engine.ID
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { .string }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Engine.ID {
            Fleet::Fleet.Source.Engine.ID(try JSON.String().parse(&input))
        }

        package func serialize(_ output: borrowing Fleet::Fleet.Source.Engine.ID, into buffer: inout Buffer) throws(JSON.Error) {
            try JSON.String().serialize(output.token, into: &buffer)
        }
    }
#endif
