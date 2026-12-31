#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Source.Swift.Plan.Refusal Tests` {
        typealias Refusal = Source::Source.Swift.Plan.Refusal

        @Test
        func `a sized call the compiler refused is told with the compiler's message`() {
            #expect(Refusal.refused(growth: nil) == "the compiler refused its call with a collection or string of 1024 elements")
            #expect(Refusal.refused(growth: "no") == "the compiler refused its call with a collection or string of 1024 elements: no")
        }

        @Test
        func `only a generic parameter that could not be inferred leaves the owner unbound`() {
            #expect(Refusal.reason(refused: "generic parameter 'T' could not be inferred") == Refusal.unbound)
            #expect(Refusal.reason(refused: "generic parameter 'T' is not used") == Refusal.refused)
            #expect(Refusal.reason(refused: "the type 'T' could not be inferred") == Refusal.refused)
            #expect(Refusal.reason(refused: nil) == Refusal.refused)
        }
    }
#endif
