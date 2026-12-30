#if Command
    import Fleet
    import Testing

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.replacing Tests` {
        @Test func `each place that holds the part holds the other, and what the other brings is not read again`() {
            #expect(Fleet.Fork.replacing("ab", in: "abxabab", with: "aab") == "aabxaabaab")
            #expect(Fleet.Fork.replacing("ab", in: "ba", with: "") == "ba")
            #expect(Fleet.Fork.replacing("", in: "ba", with: "c") == "ba")
        }
    }
#endif
