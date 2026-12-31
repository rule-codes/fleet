#if Command
    import Byte
    import Fleet
    import Fleet_Coverage
    import Testing

    @Suite struct `Fleet.Coverage.Profile Tests` {
        static func profile(counters: [Swift.UInt64]) -> [Byte] {
            var header = [Swift.UInt64](repeating: 0, count: 16)
            header[0] = 0xff6c_7072_6f66_7281
            header[1] = 10
            header[3] = 1
            header[5] = Swift.UInt64(counters.count)
            let words = header + [Swift.UInt64](repeating: 7, count: 8) + counters
            return words.flatMap { word in (0..<8).map { Byte(bitPattern: Swift.UInt8(truncatingIfNeeded: word >> (8 * $0))) } }
        }

        @Test func `a counter past the limit of llvm-profdata is capped, and every other one, a zero too, stays`() throws {
            let limit = Fleet.Coverage.Profile.limit
            let capped = try #require(Fleet.Coverage.Profile(capping: Self.profile(counters: [0, 1, limit, limit + 1, .max])))
            #expect(capped.bytes == Self.profile(counters: [0, 1, limit, limit, limit]))
        }

        @Test func `what is no raw profile of the known version is left alone`() {
            #expect(Fleet.Coverage.Profile(capping: Swift.Array(Self.profile(counters: [1]).dropLast(8))) == nil)
            #expect(Fleet.Coverage.Profile(capping: []) == nil)
        }
    }
#endif
