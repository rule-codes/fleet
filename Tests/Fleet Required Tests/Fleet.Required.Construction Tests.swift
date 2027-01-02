#if Command
    import Fleet
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Construction Tests` {
        static func built(_ text: Swift.String) -> Fleet.Required.Construction? { Fleet.Required.facts(in: text).first?.construction }

        @Test(arguments: [
            ("var a: B { B(self) }", ["B"], ["B"]),
            ("var a: B<Int> { return B<Int>(self.b) }", ["B"], ["B"]),
            ("var a: Kit.`B` { get { unsafe Kit.B.init(copy self) } }", ["Kit", "B"], ["Kit", "B"]),
            ("var a: B { .init(self) }", [], ["B"]),
            ("var a: B.C { Kit.A<Int>.C(Self.self) }", ["Kit", "A", "C"], ["B", "C"]),
            ("func a(_ c: @escaping () -> Int) -> B { B(c) }", ["B"], ["B"]),
            ("func a(c: () -> Int) -> B { B(c) }", ["B"], ["B"]),
            ("func a(c d: () -> Int) -> B { B(self) { d() } }", ["B"], ["B"]),
        ])
        func `a body that only builds a type names it, and the type it is declared with`(text: Swift.String, built: [Swift.String], declared: [Swift.String]) {
            #expect(Self.built(text) == .init(built: built, declared: declared))
        }

        @Test(arguments: [
            ("var a: B { B() }", ["B"], ["B"]),
            ("var a: Kit.B { .init() }", [], ["Kit", "B"]),
            ("static var a: Self { Self() }", ["Self"], ["Self"]),
            ("func a() -> B<Int> { return B<Int>() }", ["B"], ["B"]),
        ])
        func `a call without an argument is said to take nothing`(text: Swift.String, built: [Swift.String], declared: [Swift.String]) {
            #expect(Self.built(text) == .init(built: built, declared: declared, takesNothing: true))
        }

        @Test(arguments: ["var a: some P { B() }", "var a: B? { B() }", "func a(_ c: () -> Int) -> B { B() }"])
        func `a call without an argument builds nothing where the signature does not name the type`(text: Swift.String) {
            #expect(Self.built(text) == nil)
        }

        @Test(arguments: [
            ("struct B {}", "var a: B { B() }", []),
            ("struct B { static let b = 1\n var c: Int { 1 } }", "static var a: B { .init() }", []),
            ("struct B { let c = 1 }", "var a: B { B() }", ["a | example | "]),
            ("struct B { var c = 1 { didSet {} } }", "var a: B { B() }", ["a | example | "]),
            ("@Stored struct B {}", "var a: B { B() }", ["a | example | "]),
            ("struct B {}", "var a: B { B(b.c) }", ["a | example | "]),
            ("struct B {}", "var a: any P { B() }", ["a | example | "]),
        ])
        func `a new value of an empty struct the signature names owes nothing`(type: Swift.String, member: Swift.String, owed: [Swift.String]) {
            typealias Kit = `Fleet.Required.Package Tests`
            let line = Text.Line.Number(UInt(type.split(separator: "\n", omittingEmptySubsequences: false).count + 1))
            let said = Kit.said(
                Kit.report(
                    [Kit.file: "\(type)\n\(member)"],
                    [Kit.symbol("s:3Kit1BV", "struct", "B", line: 1), Kit.symbol("s:3Kit1a", "var", "a", line: line)]
                )
            )
            #expect(said == owed)
        }

        @Test func `an opaque result has no declared type`() {
            #expect(Self.built("var a: some P { B(self) }") == .init(built: ["B"], declared: nil))
            #expect(Self.built("var a: any P { B(self) }") == .init(built: ["B"], declared: nil))
        }

        @Test(arguments: [
            "var a: B { b(self) }", "var a: B { let b = 1; return B(self) }", "var a: B { return }", "var a: B { let b = 1 }", "var a: B { while true {} }",
            "var a: B { B(b.c) }", "var a: B { B(.c) }", "var a: B { B(1) }", "var a: B { B(b().self) }", "var a: B { b().C(self) }", "var a: B { .C(self) }", "var a: B { b[0](self) }",
            "var a: B { b[0].C(self) }",
            "var a: B { B(self) { b in C() } }", "var a: B { B(self) { C(1) } }", "var a: B { B(self) { C() {} } }", "var a: B { B(self) { c() } }", "var a: B { B(self) { C() } d: { C() } }",
            "var a: B { B(self) { 1 } }", "var a: [B] { B(self) }", "var a: B { get { B(self) } set {} }", "var a: B { mutating get { B(self) } didSet {} }",
            "func a(_ c: Int) -> B { B(c) }", "func a(_ c: () -> Int) -> B { B(self) }", "func a() { B(self) }", "var a: B { get }",
        ])
        func `a body that does anything else builds nothing`(text: Swift.String) {
            #expect(Self.built(text) == nil)
        }

        @Test func `what is built has the declared type when one path ends in the other`() {
            #expect(Fleet.Required.Construction(built: ["Kit", "B"], declared: ["B"]).isOfDeclaredType)
            #expect(Fleet.Required.Construction(built: ["B"], declared: ["Kit", "B"]).isOfDeclaredType)
            #expect(Fleet.Required.Construction(built: [], declared: ["B"]).isOfDeclaredType)
            #expect(!Fleet.Required.Construction(built: ["B", "C"], declared: ["B"]).isOfDeclaredType)
            #expect(!Fleet.Required.Construction(built: ["B"], declared: nil).isOfDeclaredType)
            #expect(Fleet.Required.Construction(built: ["B"], declared: nil).isOfOpaqueType)
            #expect(!Fleet.Required.Construction(built: [], declared: nil).isOfOpaqueType)
            #expect(!Fleet.Required.Construction(built: ["B"], declared: ["B"]).isOfOpaqueType)
        }

        @Test func `an opaque result that builds a type of the package itself still owes an example`() {
            typealias Kit = `Fleet.Required.Package Tests`
            func said(_ kind: Swift.String) -> [Swift.String] {
                Kit.said(
                    Kit.report(
                        [Kit.file: "struct B {}\nvar a: some P { B(self) }"],
                        [Kit.symbol("s:3Kit1BV", kind, "Kit.B", line: 1), Kit.symbol("s:3Kit1a", "var", "a", line: 2)]
                    )
                )
            }
            #expect(said("struct") == ["a | example | "])
            #expect(said("typealias") == [])
        }

        @Test(arguments: [
            ("var a: C.Type { C.self }", []), ("static let a = C.self", []), ("var a: B.Type { B.self }", ["a | example | "]),
            ("var a: Any.Type { c ? B.self : C.self }", ["a | example | "]),
        ])
        func `a type of a lower package that is only handed over owes nothing`(member: Swift.String, owed: [Swift.String]) {
            typealias Kit = `Fleet.Required.Package Tests`
            let said = Kit.said(
                Kit.report(
                    [Kit.file: "struct B {}\n\(member)"],
                    [Kit.symbol("s:3Kit1BV", "struct", "Kit.B", line: 1), Kit.symbol("s:3Kit1a", "var", "a", line: 2)]
                )
            )
            #expect(said == owed)
        }
    }
#endif
