#if Command
    package import JSON
    package import Fleet
    package import Source_Repair

    extension Fleet.Source.Preparation.Binding {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("kind", JSON.String()),
                JSON.Member("subject", Fleet::Fleet.Source.Subject.Binding.coder)
            )

            package init() {}
        }
    }

    extension Fleet.Source.Preparation.Binding.Coder {
        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet.Source.Preparation.Binding {
            let (kind, subject) = try object.parse(&input)
            guard kind == "package" else {
                throw .typeMismatch(expected: "package source binding", got: kind)
            }
            return .package(subject)
        }

        package func serialize(
            _ output: borrowing Fleet.Source.Preparation.Binding,
            into buffer: inout [Swift.UInt8]
        ) throws(JSON.Error) {
            switch copy output {
            case .package(let subject): try object.serialize(("package", subject), into: &buffer)
            }
        }
    }
#endif
