#if Command
    import JSON
    import Fleet

    extension Fleet.Application.Release.Try {
        struct Outcome: Swift.Sendable {
            let name: Swift.String
            let seconds: Swift.Int64
            let failure: Swift.String?
        }
    }

    extension Fleet.Application.Release.Try.Outcome {
        var line: Swift.String { "\(name)\t\(failure == nil ? "passed" : "failed")\t\(seconds) s\t\(failure ?? "")" }

        var json: JSON {
            .object([("name", .string(name)), ("seconds", .number(Swift.Int(seconds))), ("failure", failure.map(JSON.string) ?? .null)])
        }
    }
#endif
