#if Command
    import Product_Macro
    package import Rule

    extension Rule.Index {
        @Memberwise
        package struct Record: Hashable, Sendable {
            package let occurrences: [Occurrence]
        }
    }

    extension Rule.Index.Record {
        package init(parsing bytes: [Swift.UInt8]) throws(Rule.Index.Error) {
            var symbols: [Rule.Index.Symbol] = []
            var occurrences: [Rule.Index.Occurrence] = []
            for entry in try Rule.Index.Entry.entries(of: bytes, signature: "R") {
                let values = entry.values
                switch (entry.block, entry.code) {
                case (9, 1):
                    guard values.count >= 8 else { throw .malformed }
                    symbols.append(
                        .init(
                            kind: .init(code: values[0]),
                            name: try Rule.Index.text(in: entry.blob, from: 0, count: values[6]),
                            identifier: try Rule.Index.text(in: entry.blob, from: values[6], count: values[7])
                        )
                    )

                case (11, 3):
                    guard values.count >= 5, (values.count - 5).isMultiple(of: 2) else { throw .malformed }
                    var relations: [Rule.Index.Relation] = []
                    var rest = values.dropFirst(5)
                    while let roles = rest.popFirst(), let symbol = rest.popFirst() {
                        relations.append(.init(roles: .init(rawValue: roles), symbol: try Rule.Index.numbered(symbol, of: symbols)))
                    }
                    occurrences.append(
                        .init(
                            symbol: try Rule.Index.numbered(values[0], of: symbols),
                            roles: .init(rawValue: values[1]),
                            line: Swift.Int(clamping: values[2]),
                            relations: relations
                        )
                    )

                default: continue
                }
            }
            self.init(occurrences: occurrences)
        }
    }
#endif
