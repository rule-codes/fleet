#if Command
    extension Fleet.Source.Repair.Capability: JSON.Coded {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("state", JSON.String()),
                JSON.Member(
                    "reason",
                    JSON.Optional(Fleet::Fleet.Source.Reason.coder, nulls: .omitted),
                    absent: .some(nil)
                )
            )

            package init() {}
        }

        package static var coder: Coder { Coder() }
    }

    extension Fleet.Source.Repair.Capability.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Repair.Capability
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Repair.Capability {
            let (state, reason) = try object.parse(&input)
            switch (state, reason) {
            case ("automatic", nil): return .automatic
            case ("guarded", nil): return .guarded
            case ("transactional", nil): return .transactional
            case ("unavailable", let reason?): return .unavailable(reason)
            default: throw .typeMismatch(expected: "repair capability", got: state)
            }
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Repair.Capability,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            switch copy output {
            case .automatic: try object.serialize(("automatic", nil), into: &buffer)
            case .guarded: try object.serialize(("guarded", nil), into: &buffer)
            case .transactional: try object.serialize(("transactional", nil), into: &buffer)
            case .unavailable(let reason): try object.serialize(("unavailable", reason), into: &buffer)
            }
        }
    }
#endif
