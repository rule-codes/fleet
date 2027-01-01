#if Command
    import Byte
    import Git
    import Fleet
    import Fleet_Source
    import Testing

    @Suite struct `Fleet.Source.Repaired.Repair Tests` {
        static func lines(_ before: Swift.String?, _ after: Swift.String?) -> [Swift.Int] {
            Fleet.Source.Repaired.Repair.lines(before: before.map { [Byte](utf8: $0) }, after: after.map { [Byte](utf8: $0) })
        }

        @Test(arguments: [
            ("a\nb\nc\n", "a\nb\nc\n", []),
            ("", "a\n", []),
            ("a\nb", "", [1, 2]),
            ("a\nb\n", "a\n", [2]),
            ("a\nb\n", "a\nb", []),
            ("a\nb\nc\nd\ne\n", "a\nc\nx\ne\n", [2, 4]),
            ("a\nb\nc\nd\n", "x\nb\ny\nd\n", [1, 3]),
            ("x\na\nb\ny\n", "u\nb\na\nb\nv\n", [1, 4]),
            ("x\na\nb\ny\n", "u\nb\na\nv\n", [1, 3, 4]),
            ("x\na\na\ny\n", "u\na\nv\n", [1, 3, 4]),
        ])
        func `the lines of a repair are those that no longest common part keeps`(
            before: Swift.String,
            after: Swift.String,
            lines: [Swift.Int]
        ) {
            #expect(Self.lines(before, after) == lines)
        }

        @Test func `a deleted file gives all its lines, and a new one none`() {
            #expect(Self.lines("a\n\nb\n", nil) == [1, 2, 3])
            #expect(Self.lines("", nil) == [])
            #expect(Self.lines(nil, "a\n") == [])
            #expect(Self.lines(nil, nil) == [])
        }

        @Test func `lines that follow each other are written as one span`() {
            func spans(_ lines: [Swift.Int]) -> Swift.String { Fleet.Source.Repaired.Repair(rule: "r", file: "f", lines: lines).spans }
            #expect(spans([]).isEmpty)
            #expect(spans([4]) == "4")
            #expect(spans([5, 4, 1, 8, 9, 10]) == "1, 4-5, 8-10")
            #expect(spans([2, 2, 3]) == "2, 2-3")
            #expect(spans([.max, .max]) == "\(Swift.Int.max), \(Swift.Int.max)")
            #expect(spans([.min, .max]) == "\(Swift.Int.min), \(Swift.Int.max)")
        }
    }
#endif
