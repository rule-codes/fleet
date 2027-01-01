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

        @Test(arguments: ["self = f(b)", "self = try await c.f(b)", "f(of: b, .c)", "f<Int>(b)", ".init(b)", "f(Int.self, b)", "try f(for: b)(c)", "f(b, c, Int)", "b.f()"])
        func `a body that hands over every argument forwards`(body: Swift.String) {
            #expect(Self.delegation(body) == .forwarding)
        }

        @Test(arguments: [
            "f(1)", "f(c)", "f(b, g(c))", "f(b) { c }", "f(b + 1)", "self.c = b", "c = f(b)", "f(b)\nf(b)", "f(\nb)", "b", "b.c", "let c = b", "", "self = b ? .c : .d", "c[0](b)", "self + f(b)",
            "f(b, c, d.E)",
        ])
        func `a body that does more, or drops an argument, is neither`(body: Swift.String) {
            #expect(Self.delegation(body) == nil)
        }

        @Test func `the inner name of a parameter is the one handed over`() {
            #expect(Self.delegation("f(c)", "b c: Int") == .forwarding)
            #expect(Self.delegation("f(b)", "b c: Int") == nil)
            #expect(Self.delegation("f()", "") == .forwarding)
        }

        @Test(arguments: [
            ("self.value = Element(unicodeScalarLiteral: value)", "unicodeScalarLiteral value: Element.UnicodeScalarLiteralType"),
            ("self = .value(value)", "floatLiteral value: Double"),
            ("encoded(padding: padding)", "padding: Padding = .included"),
            ("Base32.encode(wrapped, into: &buffer, padding: padding)", "into buffer: inout Buffer, padding: Padding = .included"),
            ("self.init(with: Store.Lazy(source), in: { scope })", "for scope: Scope, _ source: Source"),
        ])
        func `a body that only passes its parameters on forwards`(body: Swift.String, parameters: Swift.String) {
            #expect(Self.delegation(body, parameters) == .forwarding)
        }

        @Test(arguments: [
            ("self.value = Element(unicodeScalarLiteral: value.lowercased())", "unicodeScalarLiteral value: Element.UnicodeScalarLiteralType"),
            ("self = .value(Double(value))", "integerLiteral value: Int"),
            ("self.value = value.magnitude", "floatLiteral value: Double"),
            ("encoded(padding: .included)", ""),
            ("Base32.encode(wrapped, into: &buffer, padding: .omitted, other)", "into buffer: inout Buffer"),
            ("Base32.encode(upper, lower, into: &buffer)", "into buffer: inout Buffer"),
            ("encode(second, first)", "_ first: Int, _ second: Int"),
            ("self.init(with: Store.Lazy(source), in: { fallback })", "for scope: Scope, _ source: Source"),
            ("self.init(Int(value))", "_ value: Double"),
        ])
        func `a body that changes, chooses, drops or could swap a value does not forward`(body: Swift.String, parameters: Swift.String) {
            #expect(Self.delegation(body, parameters) != .forwarding)
        }

        static let nesting = [
            "static func month(name: Name?, value: Value?, list: List?) -> Self {\n.init(name: name, type: .month(.init(value: value, list: list)))\n}",
            "static func month(name: Name?, value: Value?) -> Element {\nreturn Element(name: name, type: Self.Month(value: value))\n}",
            "init(width: Int, height: Int) {\nself.init(size: .init(width: width, height: height))\n}",
            "init(value: Value, name: Name) throws {\ntry self.init(name: name, type: .month(.init(value: value)))\n}",
            "init(value: Value) {\nself = .month(.init(value: value))\n}",
        ]

        @Test(arguments: nesting)
        func `parameters handed on inside nested initializers forward`(declaration: Swift.String) {
            #expect(Fleet.Required.facts(in: "extension Element { \(declaration) }").first?.delegation == .forwarding)
        }

        @Test(arguments: [
            "static func a(value: Value) -> Self {\n.init(type: .month(.init(value: value.lowercased())))\n}",
            "static func a(value: Value, list: List) -> Self {\n.init(type: .month(.init(value: value)))\n}",
            "static func a(value: Value) -> Self {\n.init(type: .month(.init(value: value, list: nil)))\n}",
            "static func a(value: Int) -> Self {\n.init(type: .month(.init(Double(value))))\n}",
            "static func a(value: Int) -> Self {\n.init(type: .month(.init(value)))\n}",
            "static func a(width: Int, height: Int) -> Self {\n.init(size: .init(width: height, height: width))\n}",
            "static func a(_ width: Int, _ height: Int) -> Self {\n.init(width, height, size: .init(width: width))\n}",
            "static func a(value: Value) -> Other {\n.init(type: .month(.init(value: value)))\n}",
            "static func a(value: Value) -> Self {\n.init(type: .month(Month(value: value)))\n}",
            "init(value: Value) {\nself.type = .month(.init(value: value))\n}",
        ])
        func `nested initializers that change, drop, choose or could swap a value do not forward`(declaration: Swift.String) {
            #expect(Fleet.Required.facts(in: "extension Element { \(declaration) }").first?.delegation != .forwarding)
        }

        @Test(arguments: ["self.where { $0.owner.eq(member.owner) }", "self.where { $0.owner == member }", "filter { $0.owner.id == member.id }"])
        func `a one-line query filter on its one parameter filters`(body: Swift.String) {
            #expect(Self.delegation(body, "_ member: Member") == .filtering)
        }

        @Test(arguments: [
            "self.where { $0.owner.ne(member) }", "self.where { $0.owner != member }", "self.where { $0.owner.eq(current) }",
            "self.where { $0.owner.eq(member) && $0.isOpen }", "self.order { $0.owner.eq(member) }",
        ])
        func `a filter that chooses otherwise does not filter`(body: Swift.String) {
            #expect(Self.delegation(body, "_ member: Member") != .filtering)
        }
    }
#endif
