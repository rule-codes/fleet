#if Command
    import Git
    package import JSON
    import Product_Macro
    package import Fleet

    extension Fleet.Fork.Input {
        @Memberwise
        package struct Gap: Swift.Sendable, Swift.Hashable {
            package var cause: Swift.String
            package var numbers: [Swift.Int]
            package var message: Swift.String
        }
    }

    extension Fleet.Fork.Input.Gap {
        package var symbol: Swift.String { cause.isEmpty ? (["input"] + numbers.prefix(1).map { "\($0)" }).joined(separator: " ") : cause }

        package func json(of subject: Fleet.Fork.Oracle.Subject, listed: Swift.Bool) -> JSON {
            .object([
                ("repository", .string(subject.repository.description)),
                ("revision", .string(subject.revision.description)),
                ("upstream", .string(subject.upstream)),
                ("matches", .string(subject.matches)),
                ("tag", .string(subject.tag)),
                ("kind", .string(Fleet.Fork.Difference.Kind.input.rawValue)),
                ("symbol", .string(symbol)),
                ("inputs", .number(numbers.count)),
                ("listed", .bool(listed)),
                ("message", .string(message)),
            ])
        }
    }
#endif
