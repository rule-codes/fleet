#if Command
    import Source_Identity
    import Git
    import Fleet
    import Fleet_Break
    import Fleet_Coverage
    import Fleet_Reason
    import Testing

    @Suite struct `Fleet.Break.Unrun Tests` {
        static func found(_ start: Fleet.Coverage.Position, _ end: Fleet.Coverage.Position, in sources: [Swift.String: Swift.String]) -> [Fleet.Break.Unrun] {
            Fleet.Break.Unrun.outermost([.init(file: "Side.swift", start: start, end: end, count: 0)], in: sources)
        }

        @Test func `a stretch at the top of a file has a place without a declaration`() {
            let found = Self.found(.init(line: 1, column: 6), .init(line: 1, column: 13), in: ["Side.swift": "if a { b() }"])
            #expect(found.map(\.text) == ["{ b() }"])
            #expect(found.map(\.place.name) == ["Side.swift unrun"])
        }

        @Test func `a stretch of a file that is not given is left out`() {
            #expect(Self.found(.init(line: 1, column: 1), .init(line: 1, column: 2), in: ["Other.swift": "let a = 1"]).isEmpty)
        }

        @Test func `a stretch past the end of its file has a place and no text`() {
            let found = Self.found(.init(line: 7, column: 1), .init(line: 8, column: 2), in: ["Side.swift": "let a = 1"])
            #expect(found.map(\.text) == [""])
            #expect(found.map(\.place.name) == ["Side.swift unrun"])
        }

        @Test func `two stretches that start together and end apart have places of their own`() {
            let text = ["Side.swift": "func a() { b(); c() }"]
            let short = Self.found(.init(line: 1, column: 12), .init(line: 1, column: 16), in: text)
            let long = Self.found(.init(line: 1, column: 12), .init(line: 1, column: 20), in: text)
            #expect(short.map(\.place.name) == long.map(\.place.name))
            #expect(short.map(\.place.digest) != long.map(\.place.digest))
        }
    }
#endif
