#if Command
    import Fleet
    import Fleet_Index
    import Testing

    @Suite struct `Fleet.Index.Record Tests` {
        @Test func `a file that is no index, is compressed or ends early is refused`() {
            #expect(throws: Fleet.Index.Error.signature) { try Fleet.Index.Record(parsing: Swift.Array("text".utf8)) }
            #expect(throws: Fleet.Index.Error.signature) { try Fleet.Index.Record(parsing: Swift.Array("IDXU".utf8)) }
            #expect(throws: Fleet.Index.Error.compressed) { try Fleet.Index.Record(parsing: Swift.Array("CIDXR".utf8)) }
            #expect(throws: Fleet.Index.Error.malformed) { try Fleet.Index.Record(parsing: Swift.Array("IDXR".utf8) + [0x01, 0x02, 0x03]) }
        }

        @Test func `an index of another format version is refused`() {
            let bytes: [Swift.UInt8] = Swift.Array("IDXR".utf8) + [0x21, 0x0c, 0, 0, 1, 0, 0, 0, 0x03, 0x02, 0x03, 0]
            #expect(throws: Fleet.Index.Error.version(6)) { try Fleet.Index.Record(parsing: bytes) }
        }

        private static let shop = Fleet.Index.Symbol(kind: .interface, name: "Shop", identifier: "s:4ShopVABC")
        private static let count = Fleet.Index.Symbol(kind: .function, name: "count()", identifier: "s:count")

        private static func symbols(_ writer: inout Fleet.Index.Writer, first: [Swift.UInt64] = [8, 0, 0, 0, 0, 0, 4, 11]) {
            writer.block(9) { block in
                block.abbreviation([.literal(1), .coded(1, width: 5)] + Swift.Array(repeating: .coded(2, width: 6), count: 7) + [.blob])
                block.use(0)
                block.fixed(first[0], 5)
                for value in first.dropFirst() { block.variable(value, 6) }
                block.blob("Shops:4ShopVABC")
                block.use(0)
                block.fixed(12, 5)
                for value: Swift.UInt64 in [0, 0, 0, 0, 0, 7, 7] { block.variable(value, 6) }
                block.blob("count()s:count")
            }
        }

        private static func record(_ body: (inout Fleet.Index.Writer) -> Void) -> [Swift.UInt8] {
            Fleet.Index.Writer.written("IDXR", body)
        }

        @Test func `a record gives each occurrence its symbol, line, roles and relations`() throws {
            let bytes = Self.record { writer in
                writer.block(8) { $0.record(0, [5, 0]) }
                Self.symbols(&writer)
                writer.block(11) { block in
                    block.record(3, [1, 2, 3, 1, 0])
                    block.record(3, [2, 4, 70_000, 5, 1, 512, 1, 256, 2])
                    block.record(9, [1])
                }
            }
            #expect(
                try Fleet.Index.Record(parsing: bytes).occurrences == [
                    .init(symbol: Self.shop, roles: .definition, line: 3),
                    .init(
                        symbol: Self.count,
                        roles: .reference,
                        line: 70_000,
                        relations: [.init(roles: .child, symbol: Self.shop), .init(roles: .implicit, symbol: Self.count)]
                    ),
                ]
            )
        }

        @Test func `the smallest and the widest codes and numbers a file may hold are read`() throws {
            for width in [2, 32] {
                let bytes = Self.record { writer in
                    writer.block(8, width: width) { $0.record(0, [5]) }
                }
                #expect(try Fleet.Index.Record(parsing: bytes).occurrences.isEmpty, "\(width)")
            }
            let bytes = Self.record { writer in
                writer.block(8) { block in
                    block.abbreviation([.literal(0), .coded(1, width: 64)])
                    block.use(0)
                    block.fixed(5, 64)
                    block.abbreviation([.literal(0), .coded(2, width: 2), .coded(2, width: 0)])
                    block.use(1)
                    block.variable(5, 2)
                }
            }
            #expect(try Fleet.Index.Record(parsing: bytes).occurrences.isEmpty)
            #expect(throws: Fleet.Index.Error.version(0)) {
                try Fleet.Index.Record(parsing: Self.record { $0.block(8) { $0.record(0, []) } })
            }
            #expect(throws: Fleet.Index.Error.malformed) {
                try Fleet.Index.Record(parsing: Self.record { $0.block(9) { $0.record(1, [8, 0, 0, 0, 0, 0, 0]) } })
            }
            for width in [1, 33] {
                #expect(throws: Fleet.Index.Error.malformed, "\(width)") {
                    try Fleet.Index.Record(parsing: Self.record { $0.block(8, width: width) { _ in } })
                }
            }
        }

        @Test func `a block uses the abbreviations the file states for its kind`() throws {
            let bytes = Self.record { writer in
                writer.block(0) { block in
                    block.record(1, [11])
                    block.abbreviation([.literal(3), .array, .coded(2, width: 6)])
                }
                Self.symbols(&writer)
                writer.block(11) { block in
                    block.use(0)
                    for value: Swift.UInt64 in [5, 2, 16, 40, 0, 0] { block.variable(value, 6) }
                }
            }
            #expect(try Fleet.Index.Record(parsing: bytes).occurrences == [.init(symbol: Self.count, roles: .write, line: 40)])
        }

        @Test(
            arguments: [
                [0, 2, 3, 1, 0], [3, 2, 3, 1, 0], [.max, 2, 3, 1, 0], [1, 2, 3, 1], [1, 2, 3, 1, 1, 512], [1, 2, 3, 1, 1, 512, 3],
            ] as [[Swift.UInt64]]
        )
        func `an occurrence of a symbol the record does not hold, or that stops short, is refused`(values: [Swift.UInt64]) {
            let bytes = Self.record { writer in
                Self.symbols(&writer)
                writer.block(11) { $0.record(3, values) }
            }
            #expect(throws: Fleet.Index.Error.malformed) { try Fleet.Index.Record(parsing: bytes) }
        }

        @Test(arguments: [[8, 0, 0, 0, 0, 0, 16, 0], [8, 0, 0, 0, 0, 0, 4, 12], [8, 0, 0, 0, 0, 0, 0, .max]] as [[Swift.UInt64]])
        func `a name longer than the text it lies in is refused`(first: [Swift.UInt64]) {
            #expect(throws: Fleet.Index.Error.malformed) { try Fleet.Index.Record(parsing: Self.record { Self.symbols(&$0, first: first) }) }
        }

        @Test func `a name may take all of the text it lies in, and a symbol may be neither type nor function`() throws {
            let bytes = Self.record { writer in
                Self.symbols(&writer, first: [5, 0, 0, 0, 0, 0, 15, 0])
                writer.block(11) { $0.record(3, [1, 2, 3, 1, 0]) }
            }
            #expect(
                try Fleet.Index.Record(parsing: bytes).occurrences
                    == [.init(symbol: .init(kind: .other, name: "Shops:4ShopVABC", identifier: ""), roles: .definition, line: 3)]
            )
        }

        @Test func `a list of numbers without width is no longer than the file has bits`() throws {
            let list = { (count: Swift.UInt64) in
                Self.record { writer in
                    writer.block(8) { block in
                        block.abbreviation([.literal(7), .array, .coded(1, width: 0)])
                        block.use(0)
                        block.variable(count, 6)
                    }
                }
            }
            let bits = Swift.UInt64(list(200).count * 8)
            #expect(try Fleet.Index.Record(parsing: list(bits)).occurrences.isEmpty)
            #expect(throws: Fleet.Index.Error.malformed) { try Fleet.Index.Record(parsing: list(bits + 1)) }
        }

        @Test func `an abbreviation nothing states, or that cannot be read, is refused`() {
            let bodies: [(inout Fleet.Index.Writer) -> Void] = [
                { $0.use(0) },
                { $0.abbreviation([.coded(0)]) },
                { $0.abbreviation([.coded(4)]) },
                { block in
                    block.abbreviation([.literal(7), .array])
                    block.use(0)
                },
                { block in
                    block.abbreviation([.literal(1), .array, .blob])
                    block.use(0)
                    block.variable(1, 6)
                },
                { block in
                    block.abbreviation([.blob])
                    block.use(0)
                    block.blob("")
                },
                { block in
                    block.abbreviation([.literal(1), .blob])
                    block.use(0)
                    block.variable(4_000, 6)
                },
                { block in
                    block.abbreviation([.coded(1, width: 65)])
                    block.use(0)
                },
                { block in
                    block.abbreviation([.coded(2, width: 1)])
                    block.use(0)
                },
            ]
            for (index, body) in bodies.enumerated() {
                #expect(throws: Fleet.Index.Error.malformed, "\(index)") { try Fleet.Index.Record(parsing: Self.record { $0.block(9, body) }) }
            }
            #expect(throws: Fleet.Index.Error.malformed) {
                try Fleet.Index.Record(parsing: Self.record { $0.block(0) { $0.abbreviation([.literal(1)]) } })
            }
        }

        @Test func `a number of all 64 bits is read whole, and one of more is refused`() {
            let whole = Self.record { writer in
                writer.block(8) { $0.record(0, [.max]) }
            }
            #expect(throws: Fleet.Index.Error.version(.max)) { try Fleet.Index.Record(parsing: whole) }
            let more = Self.record { writer in
                writer.block(8) { block in
                    block.fixed(3, 4)
                    for _ in 0..<14 { block.fixed(63, 6) }
                    block.fixed(1, 6)
                }
            }
            #expect(throws: Fleet.Index.Error.malformed) { try Fleet.Index.Record(parsing: more) }
            let even = Self.record { writer in
                writer.block(8) { block in
                    block.abbreviation([.literal(7), .coded(2, width: 5)])
                    block.use(0)
                    for _ in 0..<16 { block.fixed(16, 5) }
                    block.fixed(1, 5)
                }
            }
            #expect(throws: Fleet.Index.Error.malformed) { try Fleet.Index.Record(parsing: even) }
        }

        @Test func `a record cut off is refused, except between two blocks`() {
            let symbols = Self.record { Self.symbols(&$0) }
            let bytes = Self.record { writer in
                Self.symbols(&writer)
                writer.block(11) { $0.record(3, [2, 4, 7, 1, 1, 512, 1]) }
            }
            let read = (4...bytes.count).filter { count in
                do throws(Fleet.Index.Error) {
                    _ = try Fleet.Index.Record(parsing: Swift.Array(bytes[..<count]))
                    return true
                } catch {
                    #expect(error == .malformed)
                    return false
                }
            }
            #expect(read == [4, symbols.count, bytes.count])
        }

        @Test func `a record is found under the last two characters of its name`() {
            #expect(Fleet.Index.path(record: "Kit.swift-3AB9") == "records/B9/Kit.swift-3AB9")
        }
    }
#endif
