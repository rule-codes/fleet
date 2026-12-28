#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Outcome.Grown Tests` {
        typealias Grown = Fleet.Counted.Outcome.Grown

        static func grown(bytes: [Int], instructions: [Int?]) -> Grown {
            .init(zip([1024, 2048, 4096], zip(bytes, instructions)).map { .init(size: $0, calls: 0, bytes: $1.0, instructions: $1.1) })
        }

        @Test
        func `a later run keeps the fewer bytes at each size, and the instructions of the first`() {
            var first = Self.grown(bytes: [1024, 2048, 4096], instructions: [3000, 6000, 12000])
            first.lower(to: Self.grown(bytes: [512, 4096, 4096], instructions: [nil, nil, nil]))
            #expect(first == Self.grown(bytes: [512, 2048, 4096], instructions: [3000, 6000, 12000]))
        }

        @Test
        func `linear counts are read at n and 2n`() throws {
            let pair = try #require(Self.grown(bytes: [1024, 2048, 4096], instructions: [3000, 6000, 12000]).pair)
            #expect(pair.small.size == 1024)
            #expect(pair.large.size == 2048)
        }

        @Test
        func `a buffer that first outgrows its room is read at 2n and 4n, where it is linear`() throws {
            let pair = try #require(Self.grown(bytes: [0, 8240, 16432], instructions: [nil, nil, nil]).pair)
            #expect(pair.small.size == 2048)
            #expect(pair.large.size == 4096)
            #expect(!pair.large.isPastLinear(from: pair.small))
        }

        @Test
        func `quadratic work that allocates nothing is past linear by its instructions`() throws {
            let pair = try #require(Self.grown(bytes: [0, 0, 0], instructions: [2_626_061, 10_494_989, 41_963_533]).pair)
            #expect(pair.small.size == 2048)
            #expect(pair.large.isPastLinear(from: pair.small))
        }

        @Test
        func `a call whose instructions were not counted at 4n keeps its first pair`() throws {
            let pair = try #require(Self.grown(bytes: [0, 0, 0], instructions: [2_626_061, 10_494_989, nil]).pair)
            #expect(pair.small.size == 1024)
            #expect(pair.large.instructions == 10_494_989)
        }

        @Test
        func `a call counted at one size has no pair`() {
            #expect(Grown([.init(size: 1024, calls: 0, bytes: 0)]).pair == nil)
        }
    }
#endif
