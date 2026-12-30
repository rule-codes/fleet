#if Command
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Fact Tests` {
        static func bodies(_ text: Swift.String) -> [Swift.String: Fleet.Required.Fact.Body] {
            Dictionary(Fleet.Required.facts(in: text).map { ($0.name, $0.body) }, uniquingKeysWith: { first, _ in first })
        }

        @Test func `an initializer that only assigns its parameters is told from one with a body of its own`() {
            #expect(Self.bodies("struct A { init(x: Int, for y: Int) { self.x = x; self.y = y } }") == ["init": .assigning])
            #expect(Self.bodies("struct A { init(x: consuming B) { unsafe self.x = consume x } }") == ["init": .assigning])
            #expect(Self.bodies("struct A { init(x: Int) { self.x = x + 1 } }") == ["init": .written])
            #expect(Self.bodies("struct A { init(x: Int) { self.y = x } }") == ["init": .assigning])
            #expect(Self.bodies("struct A { init() {} }") == ["init": .assigning])
        }

        @Test(arguments: [
            ("x: Int, y: B", "self.a = x; self.b = y"), ("x: Int, y: Int?", "self.a = x; self.b = y"), ("x: Int, y: Int...", "self.a = x; self.b = y"),
            ("stringLiteral value: B", "self.rawValue = value"), ("x: Int, y: Int", "self.x = x; self.y = y"),
        ])
        func `an initializer that stores under other names assigns, where no two parameters share a type`(parameters: Swift.String, body: Swift.String) {
            #expect(Self.bodies("struct A { init(\(parameters)) { \(body) } }") == ["init": .assigning])
        }

        @Test(arguments: [
            ("x: Int, y: Int", "self.y = x; self.x = y"), ("x: Int, y: Int", "self.a = x; self.b = y"), ("x: Int, y: consuming Int", "self.x = x; self.b = y"),
            ("x: Int, y: B, z: Int", "self.a = x"),
        ])
        func `an initializer that stores under other names two parameters of one type could cross`(parameters: Swift.String, body: Swift.String) {
            #expect(Self.bodies("struct A { init(\(parameters)) { \(body) } }") == ["init": .written])
        }

        @Test(arguments: [
            ("var a: B.Type { B.self }", ["B"]), ("static var a: B.C.Type { get { B.C<Int>.self } }", ["B", "C"]), ("static let a = B.self", ["B"]),
        ])
        func `a property that only gives a type hands it over`(text: Swift.String, handed: [Swift.String]) {
            #expect(Fleet.Required.facts(in: text).map(\.handed) == [handed])
        }

        @Test(arguments: [
            "var a: B.Type { c ? B.self : C.self }", "var a: B.Type { if c { B.self } else { C.self } }", "var a: B.Type { f(); return B.self }",
            "var a: Self.Type { Self.self }", "var a: B { b.self }", "var a: B { B.c }", "var a: B.Type { get { B.self } set {} }",
        ])
        func `a property that does more, or gives no type, hands over none`(text: Swift.String) {
            #expect(Fleet.Required.facts(in: text).map(\.handed) == [nil])
        }

        @Test func `a static value is a constant when it is written with literals only`() {
            let text = """
                extension A {
                    static let one = Self(rawValue: 1)
                    static let list: [Int] = [1, -2]
                    static let code = B.C(encode: [.a, .`2`] as [B], case: .ignored)
                    static let bare = B.C()
                    static let made = compute(1)
                    static let sum = one + 1
                    static let text = "\\(one)"
                    static var shown: Int { 1 }
                }
                """
            #expect(
                Self.bodies(text) == [
                    "one": .constant, "list": .constant, "code": .constant, "bare": .stored, "made": .written, "sum": .written, "text": .written, "shown": .written,
                ]
            )
        }

        @Test(arguments: [
            "var a: B { \"time\" }", "var a: B { get { \"time\" } }", "var a: B { return \"yes\" }", "var a: B { -1 }", "var a: B { true }", "func a() -> B { \"inert\" }",
            "static let a: B = .extension(\"pptx\")", "static var a: B { .extension(\"pptx\") }", "static let a = B(rawValue: 1)", "static let a: B = .init(\"pptx\")",
        ])
        func `a declaration that only gives one literal is told`(text: Swift.String) {
            #expect(Fleet.Required.facts(in: text).map(\.isLiteral) == [true])
        }

        @Test(arguments: [
            "static let a: B = [.flow, .phrasing]", "var a: B { [\"flow\"] }", "static let a: B = .init(model: .categories([.phrasing]))",
            "static let a = B(code: 1, name: \"b\")", "static let a: B = .make(c)", "static let a = B.encode(\"b\")", "static let a = make(\"b\")",
            "var a: B { \"\\(c)\" }", "var a: B { .c }", "var a: B { \"b\" + c }", "var a: B { f(); return \"b\" }", "var a: B { get { \"b\" } set {} }",
        ])
        func `a table, a computed value and a settable property are not a literal`(text: Swift.String) {
            #expect(Fleet.Required.facts(in: text).map(\.isLiteral) == [false])
        }

        @Test func `a stored property has no body, one that observes its changes has`() {
            #expect(Self.bodies("struct A { var a = 1; var b: Int { didSet { log() } }; var c: Int { 1 } }") == ["a": .stored, "b": .written, "c": .written])
            #expect(Self.bodies("protocol P { var a: Int { get }; func f() }") == ["a": .absent, "f": .absent])
        }

        @Test(arguments: [
            ("1.5", Fleet.Required.Fact.Body.constant), ("true", .constant), ("nil", .constant), ("-1", .constant), ("(1, 2)", .constant), ("(1, f())", .written),
            ("[:]", .constant), ("[1: \"a\"]", .constant), ("[1: f()]", .written), ("[f(): 1]", .written), ("[1, f()]", .written),
            (".a", .constant), ("a.b", .written), ("A.b", .constant), ("a.init(1)", .constant), ("A<Int>(1)", .constant), ("`2`(1)", .constant),
            ("A { 1 }", .written), ("A(f())", .written), ("[] as [A]", .constant), ("a as A", .written), ("1 + 1", .written), ("a", .written),
            ("a()", .written), ("A()", .stored), ("A() {}", .written), ("{ 1 }", .written),
        ])
        func `the value of a static property is a constant, a call or an empty value`(value: Swift.String, body: Fleet.Required.Fact.Body) {
            #expect(Self.bodies("extension A { static let one = \(value) }") == ["one": body])
            #expect(Self.bodies("let one = \(value)") == ["one": body])
            #expect(Self.bodies("struct A { let one = \(value) }") == ["one": .stored])
        }

        @Test func `each kind of declaration is read, a pattern of several names is not`() {
            let text = """
                class A { class var a: Int; deinit { f() } }
                actor B { deinit {}; func `g h`() {}; subscript(i: Int) -> Int { i } }
                protocol C { init(); subscript(i: Int) -> Int { get } }
                let (d, e) = (1, 2)
                enum F { static func == (a: F, b: F) -> Bool { true } }
                """
            let facts = Fleet.Required.facts(in: text)
            #expect(facts.map(\.name) == ["a", "deinit", "deinit", "g h", "subscript", "init", "subscript", "=="])
            #expect(facts.map(\.body) == [.stored, .written, .stored, .stored, .written, .absent, .absent, .written])
            #expect(facts.map(\.line) == [1, 1, 2, 2, 2, 3, 3, 5])
        }

        @Test func `a deinitializer without a body is told from an empty one`() {
            #expect(Self.bodies("class A { deinit }") == ["deinit": .absent])
            #expect(Self.bodies("class A { deinit {} }") == ["deinit": .stored])
        }

        @Test(arguments: [("set {}", true), ("_modify { yield &b }", true), ("mutate { &b }", true), ("mutating get { 1 }", false), ("willSet {}", false)])
        func `an accessor that writes makes a property settable`(accessor: Swift.String, settable: Swift.Bool) {
            #expect(Fleet.Required.facts(in: "struct A { var a: Int { get { b } \(accessor) } }").map(\.isSettable) == [settable])
        }

        @Test(arguments: [
            "self.x = x; f()", "self.x = x; let y = 1", "x = x", "A.x = x", "self.x = y", "self.x += x", "self.x = f(x)", "self.x = x as A", "self = x",
        ])
        func `an initializer that does anything beside assigning its parameters has a body`(body: Swift.String) {
            #expect(Self.bodies("struct A { init(x: Int) { \(body) } }") == ["init": .written])
        }

        @Test func `a setter and a failable initializer are noted`() {
            let facts = Fleet.Required.facts(in: "struct A { var a: Int { get { 1 } set { f(newValue) } }; init?(b: Int) { nil } }")
            #expect(facts.map(\.isSettable) == [true, false])
            #expect(facts.map(\.isFailable) == [false, true])
        }
    }
#endif
