#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Table<Row> {
            private var rows: [Row]
            private let absent: Row

            init(_ rows: [Row] = [], absent: Row) {
                self.rows = rows
                self.absent = absent
            }
        }
    }

    extension Fleet.Trap {
        static func every<Key, Rows: Swift.ExpressibleByArrayLiteral>(_ key: Key, of table: [Key: Rows]) -> Rows { table[key] ?? [] }
    }

    extension Fleet.Trap.Table: Swift.Sequence {
        func makeIterator() -> Swift.IndexingIterator<[Row]> { rows.makeIterator() }
    }

    extension Fleet.Trap.Table {
        var count: Swift.Int { rows.count }

        var numbers: Swift.Range<Swift.Int> { rows.indices }

        subscript(_ number: Swift.Int) -> Row {
            _read {
                if rows.indices.contains(number) { yield rows[number] } else { yield absent }
            }
            _modify {
                if rows.indices.contains(number) {
                    yield &rows[number]
                } else {
                    var none = absent
                    yield &none
                }
            }
        }

        mutating func append(_ row: Row) { rows.append(row) }

        mutating func keep(first count: Swift.Int) {
            while rows.count > count, rows.popLast() != nil {}
        }
    }
#endif
