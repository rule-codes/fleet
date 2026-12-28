#if Command
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Delegation Tests` {
        static func delegation(_ body: Swift.String, _ parameters: Swift.String = "_ b: Int") -> Fleet.Required.Delegation? {
            Fleet.Required.facts(in: "extension A { init(\(parameters)) { \(body) } }").first?.delegation
        }

        @Test(arguments: ["self = .c", "self = B.c", "self = try B.c", "return .c", "B.c"])
        func `a body that gives one fixed member is fixed`(body: Swift.String) {
            #expect(Self.delegation(body) == .fixed)
        }

        @Test(arguments: ["self = f(b)", "self = try await c.f(b)", "f(of: b, .c)", "f<Int>(b)", ".init(b)", "f(Int.self, b)", "try f(for: b)(c)"])
        func `a body that hands over every argument forwards`(body: Swift.String) {
            #expect(Self.delegation(body) == .forwarding)
        }

        @Test(arguments: [
            "f(1)", "f(c)", "f(b, g(c))", "f(b) { c }", "f(b + 1)", "self.c = b", "c = f(b)", "f(b)\nf(b)", "f(\nb)", "b", "b.c", "let c = b", "", "self = b ? .c : .d", "c[0](b)", "self + f(b)",
        ])
        func `a body that does more, or drops an argument, is neither`(body: Swift.String) {
            #expect(Self.delegation(body) == nil)
        }

        @Test func `the inner name of a parameter is the one handed over`() {
            #expect(Self.delegation("f(c)", "b c: Int") == .forwarding)
            #expect(Self.delegation("f(b)", "b c: Int") == nil)
            #expect(Self.delegation("f()", "") == .forwarding)
        }
    }
#endif
