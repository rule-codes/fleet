#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Index {
        @Memberwise
        package struct Record: Hashable, Sendable {
            package let occurrences: [Occurrence]
        }
    }

    extension Fleet.Index.Record {
        package init(parsing bytes: [Swift.UInt8]) throws(Fleet.Index.Error) {
            var symbols: [Fleet.Index.Symbol] = []
            var occurrences: [Fleet.Index.Occurrence] = []
            for entry in try Fleet.Index.Entry.entries(of: bytes, signature: "R") {
                let values = entry.values
                switch (entry.block, entry.code) {
                case (9, 1):
                    guard values.count >= 8 else { throw .malformed }
                    symbols.append(
                        .init(
                            kind: .init(code: values[0]),
                            name: try Fleet.Index.text(in: entry.blob, from: 0, count: values[6]),
                            identifier: try Fleet.Index.text(in: entry.blob, from: values[6], count: values[7])
                        )
                    )

                case (11, 3):
                    guard values.count >= 5, (values.count - 5).isMultiple(of: 2) else { throw .malformed }
                    var relations: [Fleet.Index.Relation] = []
                    var rest = values.dropFirst(5)
                    while let roles = rest.popFirst(), let symbol = rest.popFirst() {
                        relations.append(.init(roles: .init(rawValue: roles), symbol: try Fleet.Index.numbered(symbol, of: symbols)))
                    }
                    occurrences.append(
                        .init(
                            symbol: try Fleet.Index.numbered(values[0], of: symbols),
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
