#if Command
    import Fleet
    import Compiler
    import Compiler_Symbol_Graph
    import Compiler_Symbol_Index
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Stray Tests` {
        typealias Kit = `Fleet.Required.Package Tests`

        static func strays(_ file: Swift.String = Kit.test, uses identifiers: Swift.String...) -> [Swift.String?] {
            Kit.report(
                [Kit.file: "struct A {}\nfunc f() {}", "Sources/Kit/B.swift": "struct B {}"],
                [
                    Kit.symbol("s:3Kit1AV", "struct", "A", line: 1), Kit.symbol("s:3Kit1f", "func", "f()", line: 2),
                    Kit.symbol("s:3Kit1BV", "struct", "B", line: 1, file: "Sources/Kit/B.swift"),
                ],
                tests: [file: "@Test func one() { #expect(true) }"],
                records: [file: identifiers.map { Kit.use($0, line: 1) }]
            ).strays.map(\.source)
        }

        @Test func `a test that uses nothing of its source file strays, and names that file`() {
            #expect(Self.strays(uses: "s:3Kit1BV") == [Kit.file])
            #expect(Self.strays() == [Kit.file])
            #expect(Self.strays(uses: "s:3Kit1f") == [])
            #expect(Fleet.Required.Stray.broken == "J2")
        }

        @Test func `a synthesized member of a type of the file is a use of the file`() {
            #expect(Self.strays(uses: "s:3Kit1AV4made") == [])
            #expect(Self.strays(uses: "s:3Kit1f4made") == [Kit.file])
        }

        @Test func `a test beside no source file strays without one, unless it is a journey`() {
            #expect(Self.strays("Tests/Kit Tests/C Tests.swift", uses: "s:3Kit1AV") == [nil])
            #expect(Self.strays("Tests/Kit Journeys/C Tests.swift", uses: "s:3Kit1AV") == [])
        }
    }
#endif
