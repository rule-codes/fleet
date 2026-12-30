#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Table Tests` {
        typealias Table = Fleet.Trap.Table

        @Test func `a number without a row reads as the absent row, and a write to it changes nothing`() {
            var table = Table([1, 2], absent: 0)
            #expect([table[-1], table[0], table[1], table[2]] == [0, 1, 2, 0])
            table[1] = 5
            table[2] = 7
            table[-1] += 1
            #expect(Swift.Array(table) == [1, 5])
            #expect(table[2] == 0)
        }

        @Test func `a table keeps its first rows and no more`() {
            var table = Table([1, 2, 3], absent: 0)
            table.keep(first: 2)
            #expect(Swift.Array(table) == [1, 2])
            table.append(4)
            #expect(table.numbers == 0..<3)
            table.keep(first: 9)
            #expect(table.count == 3)
            table.keep(first: -1)
            #expect(table.count == 0)
        }

        @Test func `a list a table does not hold is empty`() {
            #expect(Fleet.Trap.every("a", of: ["a": [1]]) == [1])
            #expect(Fleet.Trap.every("b", of: ["a": [1]]) == [])
        }
    }
#endif
