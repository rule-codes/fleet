#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Standard Tests` {
        typealias Standard = Fleet.Trap.Standard

        @Test func `an atomic or a lock takes every value in the operations known, and in no other`() {
            #expect(Standard.synchronized("s:15Synchronization6AtomicV4load", "load"))
            #expect(!Standard.synchronized("s:15Synchronization6AtomicV4load", "add"))
            #expect(!Standard.synchronized("s:1t6AtomicV4load", "load"))
        }

        @Test func `an operation of a protocol asks something of its value only where a conformance can trap on it`() {
            #expect(!Standard.demands("s:SF1pyxx_xtF", "+", ["", ""]))
            #expect(!Standard.demands("s:SB6randomxyF", "+", ["", ""]))
            #expect(Standard.demands("s:SjRzrlE1poiyxx_xtF", "+", ["", ""]))
            #expect(Standard.demands("s:Sm6insert", "insert", ["", "at"]))
            #expect(!Standard.demands("s:s10SetAlgebraP6insert", "insert", [""]))
            #expect(Standard.demands("s:Sz", "init", [""]))
            #expect(!Standard.demands("s:Sz", "init", ["clamping"]))
            #expect(!Standard.demands("s:Sh6remove", "remove", [""]))
            #expect(!Standard.demands("s:Sl5countSivp", "count", []))
        }

        @Test func `a parser's operations take every value, a cast does not, and a marker asks for no member`() {
            #expect(Standard.syntax("s:11SwiftSyntax", "trimmed"))
            #expect(!Standard.syntax("s:11SwiftSyntax", "cast"))
            #expect(!Standard.syntax("s:1t", "trimmed"))
            #expect(Standard.markers == ["s:s8CopyableP", "s:s9EscapableP", "s:s8SendableP", "s:s15BitwiseCopyableP"])
        }

        @Test func `the bytes of a text in an encoding are no place, and another operation of the library is not known`() {
            #expect(Standard.outside("s:SS10FoundationE4data5using"))
            #expect(Standard.outside("s:SS20FoundationEssentialsE4data5using"))
            #expect(!Standard.outside("s:SS10FoundationE5other"))
            #expect(!Standard.outside("s:SS3count"))
        }

        @Test func `a function of the system that takes only numbers is known by its whole name, and not one of a header of the package`() {
            #expect(Standard.outside("c:@F@close"))
            #expect(!Standard.outside("c:own.h@F@close"))
            #expect(!Standard.outside("c:@F@close_range"))
        }

        @Test func `bytes take a value added to them, and not a count that may be negative`() {
            #expect(Standard.data("s:10Foundation4DataV", "append", [""]))
            #expect(Standard.data("s:20FoundationEssentials4DataV", "init", [""]))
            #expect(!Standard.data("s:10Foundation4DataV", "init", ["count"]))
            #expect(!Standard.data("s:10Foundation4DataV", "init", ["capacity"]))
            #expect(!Standard.data("s:10Foundation4DataV", "subdata", ["in"]))
            #expect(!Standard.data("s:10Foundation4DateV", "append", [""]))
        }

        @Test func `the count a call takes is found by its labels`() {
            #expect(Standard.counted("repeatElement", ["", "count"]) == 1)
            #expect(Standard.counted("repeatElement", [""]) == nil)
            #expect(Standard.counted("withUnsafeTemporaryAllocation", ["of", "capacity", ""]) == 1)
            #expect(Standard.counted("withUnsafeTemporaryAllocation", ["byteCount", "alignment", ""]) == nil)
            #expect(Standard.counted("extracting", ["first"]) == 0)
            #expect(Standard.counted("extracting", [""]) == nil)
            #expect(Standard.counted("prefix", [""]) == nil)
        }
    }
#endif
