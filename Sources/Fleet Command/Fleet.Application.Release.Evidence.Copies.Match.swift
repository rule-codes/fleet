#if Command
    import Fleet
    import JSON

    extension Fleet.Application.Release.Evidence.Copies {
        struct Match: Swift.Sendable, Swift.Equatable {
            let file: Swift.String
            let line: Swift.Int
            var count: Swift.Int
            let source: Swift.String
            let sourceFile: Swift.String
            let sourceLine: Swift.Int
        }
    }

    extension Fleet.Application.Release.Evidence.Copies.Match {
        var json: JSON {
            .object([
                ("file", .string(file)), ("line", .number(line)), ("lines", .number(count)), ("source", .string(source)),
                ("source file", .string(sourceFile)), ("source line", .number(sourceLine)),
            ])
        }
    }
#endif
