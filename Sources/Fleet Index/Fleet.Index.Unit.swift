#if Command
    package import Path
    import Product_Macro
    package import Fleet

    extension Fleet.Index {
        @Memberwise
        package struct Unit: Hashable, Sendable {
            package let module: Swift.String
            package let file: Path::Path?
            package let isDebug: Swift.Bool
            package let records: [Source]
        }
    }

    extension Fleet.Index.Unit {
        package init(parsing bytes: [Swift.UInt8]) throws(Fleet.Index.Error) {
            let entries = try Fleet.Index.Entry.entries(of: bytes, signature: "U")
            guard let info = entries.first(where: { $0.block == 9 && $0.code == 1 }), info.values.count >= 13,
                let buffer = entries.first(where: { $0.block == 12 && $0.code == 5 })?.blob
            else { throw .malformed }
            let paths = entries.filter { $0.block == 12 && $0.code == 4 }.map(\.values)

            func path(_ number: Swift.UInt64) throws(Fleet.Index.Error) -> Swift.String {
                guard number > 0 else { return "" }
                let path = try Fleet.Index.numbered(number, of: paths)
                guard path.count >= 5 else { throw .malformed }
                let directory = try Fleet.Index.text(in: buffer, from: path[1], count: path[2])
                let name = try Fleet.Index.text(in: buffer, from: path[3], count: path[4])
                let base = path[0] == 1 ? try Fleet.Index.text(in: buffer, from: info.values[1], count: info.values[2]) : ""
                return [base, directory, name].filter { !$0.isEmpty }.joined(separator: "/")
            }

            var records: [Source] = []
            for entry in entries where entry.block == 10 && entry.code == 2 {
                guard entry.values.count >= 3 else { throw .malformed }
                guard entry.values[0] == 1 else { continue }
                records.append(.init(file: Path::Path(checking: try path(entry.values[2])), record: Swift.String(decoding: entry.blob, as: Swift.UTF8.self)))
            }
            self.init(
                module: Swift.String(decoding: info.blob.prefix(Swift.Int(Swift.min(info.values[10], Swift.UInt64(info.blob.count)))), as: Swift.UTF8.self),
                file: Path::Path(checking: try path(info.values[7])),
                isDebug: info.values[8] == 1,
                records: records
            )
        }
    }
#endif
