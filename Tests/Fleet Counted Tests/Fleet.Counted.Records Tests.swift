#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Records Tests` {
        @Test
        func `a record made through a function that passes its name on is read from the function's calls`() {
            let helper = """
                extension Allocations {
                    static func reading(_ call: Swift.String, _ text: Swift.String, expected: Swift.UInt, _ body: (Swift.String) -> Swift.Void) {
                        Self.record(call, expected: expected) { body(text) }
                    }
                    static func twice(of call: Swift.String, _ text: Swift.String) {
                        Self.reading(call, text, expected: 2) { _ in }
                    }
                }
                """
            let calls = """
                extension Allocations {
                    @Test func `a`() { Self.reading("JSON.Bool.parse(_:)", "true", expected: 0) { Benchmark.consume($0) } }
                    @Test func `b`() { Self.twice(of: "JSON.Null.parse(_:)", "null") }
                    @Test func `c`() { Self.reading("JSON.parse(\\(1))", "null", expected: 0) { _ in } }
                }
                """
            let records = Fleet.Counted.Records(in: [calls, helper])
            #expect(records.names == ["JSON.Bool.parse(_:)", "JSON.Null.parse(_:)"])
            #expect(records.unread == [])
        }

        @Test
        func `a record whose name is a constant is read from the constant`() {
            let text = """
                extension Allocations {
                    static let block = "Coder.buildPartialBlock(first:)"
                    @Test func `a`() { Self.record(Self.block, expected: 0) {} }
                    @Test func `b`() {
                        let prism = "Optic.fold(_:) "
                            + "where S == T"
                        Self.record(prism, expected: 0) {}
                    }
                }
                """
            let records = Fleet.Counted.Records(in: [text])
            #expect(records.names == ["Coder.buildPartialBlock(first:)", "Optic.fold(_:) where S == T"])
            #expect(records.unread == [])
        }

        @Test
        func `a record whose name cannot be read is refused with how to write it`() throws {
            let text = """
                extension Allocations {
                    @Test func `a`() {
                        for call in Self.calls { Self.record(call, expected: 0) {} }
                    }
                }
                """
            let records = Fleet.Counted.Records(in: [text])
            #expect(records.names == [])
            let unread = try #require(records.unread.first)
            #expect(Fleet.Counted.Records.advice(for: unread).contains("Self.record(call) names its declaration in a way that is not read: write the name as a string literal"))
        }

        @Test
        func `the function of a test is found by the name the run shows`() {
            let text = """
                extension Allocations {
                    @Test func `Kit.run(_:)`() {}
                    @Testing::Test("a shown name") func shown() {}
                }
                """
            #expect(Fleet.Counted.Records.function(testing: "Kit.run(_:)", in: text) == "Kit.run(_:)")
            #expect(Fleet.Counted.Records.function(testing: "a shown name", in: text) == "shown")
            #expect(Fleet.Counted.Records.function(testing: "Kit.size", in: text) == nil)
        }
    }
#endif
