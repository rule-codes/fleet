#if Command
    import Fleet
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Log.undeclared Tests` {
        typealias Log = Fleet.Composition.Log

        @Test func `each package that asks for a trait another does not declare is named once, with the error`() {
            let end = "is not declared by package 'router' (router). The available traits declared by this package are: JSON."
            let several = "Trait 'XML' enabled by parent packages 'amazon-s3' (amazon-s3), 'OpenAPI' (openapi) \(end)"
            let one = "Trait 'XML' enabled by package 'openapi' (openapi) \(end)"
            let found = Log.undeclared(in: "Fetching a\n\u{1B}[31merror: \u{1B}[0m\(several)\nerror: \(one)\nerror: fatalError\n")
            #expect(found.map(\.package) == ["amazon-s3", "openapi"])
            #expect(found.map(\.reason) == [several, several])
            #expect(Log.undeclared(in: "error: \(one)").map(\.package) == ["openapi"])
        }

        @Test(arguments: [
            "Package 'openapi' (openapi) enables traits [XML, JSON] on package 'router' (router) that declares no traits.",
            "Disabled default traits by package 'openapi' (openapi) on package 'router' (router) that declares no traits. This is prohibited.",
        ])
        func `a package that asks for traits of one that declares none is named`(line: Swift.String) {
            let found = Log.undeclared(in: "error: \(line)\nerror: fatalError\n")
            #expect(found.map(\.package) == ["openapi"])
            #expect(found.map(\.reason) == [line])
        }

        @Test(arguments: [
            "Trait 'XML' enabled by package 'a' (a) is not declared by package 'b' (b).",
            "error: Trait 'XML' enabled by trait 'All' is not declared by package 'b' (b).",
            "error: Trait 'XML' is not declared by package 'b' (b).",
            "error: Dependencies could not be resolved because 'a' depends on 'b'",
        ])
        func `another line names no package`(line: Swift.String) {
            #expect(Log.undeclared(in: line).isEmpty)
        }
    }
#endif
