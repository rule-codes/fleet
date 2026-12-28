#if Command
    import Git
    package import Path
    package import JSON
    import Product_Macro
    package import Fleet

    extension Fleet.Fork.Oracle {
        @Memberwise
        package struct Gap: Swift.Sendable, Swift.Hashable {
            package var kind: Kind
            package var file: Path::Path? = nil
            package var line: Swift.Int = 0
            package var column: Swift.Int = 0
            package var symbol: Swift.String = ""
            package var message: Swift.String
            package var round: Swift.Int = 0
        }
    }

    extension Fleet.Fork.Oracle.Gap {
        package var place: Self {
            var place = self
            (place.message, place.round) = (kind == .run ? message : "", 0)
            return place
        }

        package func json(of subject: Fleet.Fork.Oracle.Subject, in review: Fleet.Fork.Review<Self> = .init()) -> JSON {
            .object([
                ("repository", .string(subject.repository.description)),
                ("revision", .string(subject.revision.description)),
                ("upstream", .string(subject.upstream)),
                ("matches", .string(subject.matches)),
                ("kind", .string(kind.rawValue)),
                ("file", .string(file?.string ?? "")),
                ("line", .number(line)),
                ("column", .number(column)),
                ("symbol", .string(symbol)),
                ("message", .string(message)),
                ("round", .number(round)),
                ("listed", .bool(review.accepted.contains(self))),
            ])
        }
    }
#endif
