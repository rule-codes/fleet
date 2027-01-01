#if Command
    extension Fleet.Source.Subject.Binding {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("identity", JSON.String()),
                JSON.Member("digest", JSON.String())
            )

            package init() {}
        }
    }

    extension Fleet.Source.Subject.Binding.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Subject.Binding
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Subject.Binding {
            let (identity, digest) = try object.parse(&input)
            guard let parsed = NIST.FIPS.`180`.Digest(hex: digest) else {
                throw .typeMismatch(expected: "lowercase hex digest", got: "other")
            }
            return Fleet::Fleet.Source.Subject.Binding(identity: identity, digest: parsed)
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Subject.Binding,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            try object.serialize((output.identity, output.digest.hex), into: &buffer)
        }
    }
#endif
