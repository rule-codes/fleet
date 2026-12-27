#if Command
    import Rule
    import Testing

    @testable import Rule_Required

    @Suite struct `Rule.Required.Conformance Tests` {
        @Test(arguments: [
            ("Swift.ExpressibleByArrayLiteral", Rule.Required.Kind.example), ("Swift.Error", .example), ("Swift.Identifiable", .example),
            ("Other.View", .snapshot), ("Other.`Document`", .snapshot),
            ("Swift.RawRepresentable", .trip), ("Swift.LosslessStringConvertible", .trip), ("Kit.Coder.`Protocol`", .trip),
            ("Swift.Hashable", .law), ("", .law),
        ])
        func `the name of a protocol says which test its witnesses owe`(name: Swift.String, kind: Rule.Required.Kind) {
            #expect(Rule.Required.Conformance.kind(of: name) == kind)
        }

        @Test(arguments: [
            ("func f() -> SQL.Select<A>", true), ("func f() -> SQL.SelectOf<A>", true), ("var a: SQL.Insert", true), ("func f(a: SQL.Insert) -> Int", false),
            ("func f() -> SQL.Table", false), ("func f() -> Kit.Select", false), ("func f() -> SQL.Select.Row", false), ("func f()", false), ("func f() -> SQL", false),
        ])
        func `a declaration is a statement when it gives one of SQL's four`(declaration: Swift.String, holds: Swift.Bool) {
            #expect(Rule.Required.Conformance.isStatement(declaration) == holds)
        }
    }
#endif
