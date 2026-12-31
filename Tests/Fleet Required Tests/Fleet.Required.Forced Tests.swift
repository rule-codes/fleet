#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Fleet
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Forced Tests` {
        static let generics = "<Left, Right>"
        static let map =
            "static func map<New, E>(_ either: consuming Either, right transform: (consuming Right) throws(E) -> New) throws(E) -> Either<Left, New> where E : Error"

        static func owed(
            _ function: Swift.String,
            cases: [Swift.String] = ["case left(Left)", "case right(Right)"],
            constraints: [Swift.String] = ["E: Error"],
            requirements: [Swift.String] = [],
            kind: Swift.String = "type.method"
        ) -> [Swift.String] {
            typealias Package = `Fleet.Required.Package Tests`
            let type = Package.symbol("s:3Kit6EitherO", "enum", "Either", line: 1, declaration: "enum Either\(generics)")
            let members = cases.enumerated().map { index, declaration in
                Package.symbol("s:3Kit6EitherO\(index)", "enum.case", "Either.c\(index)", line: 2, declaration: declaration)
            }
            let method = Compiler.Symbol(
                identifier: "s:3Kit6EitherO3map",
                kind: kind,
                components: ["Either", "map(_:right:)"],
                declaration: function,
                requirements: requirements,
                constraints: constraints,
                location: "file:///kit/\(Package.file)",
                line: 4
            )
            let report = Package.report(
                [Package.file: "enum Either\(generics) {\n\n}\nextension Either { static func map() { compute(1) } }"],
                [type] + members + [method],
                (members + [method]).map { Package.of($0.identifier, type.identifier) }
            )
            return report.obligations.filter { $0.kind == .example }.map(\.declaration)
        }

        @Test(arguments: [
            map,
            "static func map<New, Other, E>(_ either: consuming Either, left a: (consuming Left) throws(E) -> New, right b: (consuming Right) throws(E) -> Other) throws(E) -> Either<New, Other> where E : Error",
            "@_lifetime(copy self) consuming func map<New, E>(right transform: (consuming Right) throws(E) -> New) throws(E) -> Either<Left, New> where E : Error",
            "static func map<New, E>(_ either: Self, right transform: (Right) throws(E) -> New) throws(E) -> Either<Left, New> where E : Error",
        ])
        func `a function whose types leave one way to write it owes no example`(function: Swift.String) {
            #expect(Self.owed(function) == [])
        }

        @Test(arguments: [
            "static func map(_ either: Either) -> Either<Right, Left>",
            "static func map<New>(_ either: Either, right transform: (Right) -> New) -> Either<Left, Left>",
            "static func map<New>(_ either: Either, right transform: (Right) -> New) throws -> Either<Left, New>",
            "static func map(_ either: Either, right transform: (Right) -> Right) -> Either<Left, Right>",
            "static func map<New>(_ either: Either, right transform: (Right, Int) -> New) -> Either<Left, New>",
            "static func map<New>(_ either: Either, other: Either, right transform: (Right) -> New) -> Either<Left, New>",
            "static func map<New>(_ either: inout Either, right transform: (Right) -> New) -> Either<Left, New>",
            "static func map<New>(_ either: Either, right transform: (Right) -> [New]) -> Either<Left, [New]>",
            "static func map<Left>(_ either: Either, right transform: (Right) -> Left) -> Either<Left, Left>",
            "static func map<New>(_ either: Either, right transform: (Right) throws -> New) -> Either<Left, New>",
        ])
        func `a function that could be written wrongly owes its example`(function: Swift.String) {
            #expect(Self.owed(function, constraints: []) == ["Either.map(_:right:)"])
        }

        @Test(arguments: [
            ["case left(Left)", "case right(Left)"], ["case left(Left)", "case right(Right)", "case neither"],
            ["case left([Left])", "case right(Right)"], ["case left(Left, Left)", "case right(Right)"],
        ])
        func `a type that holds two values alike, none, or more than its parameter leaves the example owed`(cases: [Swift.String]) {
            #expect(Self.owed(Self.map, cases: cases) == ["Either.map(_:right:)"])
        }

        @Test func `an instance method is judged as a static one is`() {
            let method = "consuming func map<New>(right transform: (Right) -> New) -> Either<Left, New>"
            #expect(Self.owed(method, constraints: [], kind: "method") == [])
        }

        @Test func `a constraint beside Error on the failure leaves the example owed`() {
            #expect(Self.owed(Self.map, constraints: ["E: Error", "Right: Numeric"]) == ["Either.map(_:right:)"])
            #expect(Self.owed(Self.map, requirements: ["Left == Right"]) == ["Either.map(_:right:)"])
        }

        static func value(
            _ declaration: Swift.String,
            kind: Swift.String = "property",
            requirements: [Swift.String] = ["Left == Never"],
            constraints: [Swift.String] = []
        ) -> [Swift.String] {
            typealias Package = `Fleet.Required.Package Tests`
            let type = Package.symbol("s:3Kit6EitherO", "enum", "Either", line: 1, declaration: "enum Either\(generics)")
            let members = ["case left(Left)", "case right(Right)"].enumerated().map { index, declaration in
                Package.symbol("s:3Kit6EitherO\(index)", "enum.case", "Either.c\(index)", line: 2, declaration: declaration)
            }
            let member = Compiler.Symbol(
                identifier: "s:3Kit6EitherO5value",
                kind: kind,
                components: ["Either", "value"],
                access: "public",
                declaration: declaration,
                requirements: requirements,
                constraints: constraints,
                location: "file:///kit/\(Package.file)",
                line: 4
            )
            let report = Package.report(
                [Package.file: "enum Either\(generics) {\n\n}\nextension Either { var value: Right { switch self { default: compute(self) } } }"],
                [type] + members + [member],
                (members + [member]).map { Package.of($0.identifier, type.identifier) }
            )
            return report.obligations.filter { $0.kind == .example }.map(\.declaration)
        }

        @Test(arguments: [
            ("var value: Right { get }", "property", "Left == Never"),
            ("consuming func value() -> Right", "method", "Left == Swift.Never"),
        ])
        func `a member that Never leaves one result owes no example`(declaration: Swift.String, kind: Swift.String, requirement: Swift.String) {
            #expect(Self.value(declaration, kind: kind, requirements: [requirement]) == [])
        }

        @Test(arguments: [
            ("var value: Right? { get }", "property"),
            ("var value: Int { get }", "property"),
            ("var value: Right { get set }", "property"),
            ("func value(_ other: Right) -> Right", "method"),
            ("func value<New>() -> Right", "method"),
            ("func value() throws -> Right", "method"),
            ("subscript(index: Int) -> Right { get }", "property"),
        ])
        func `a member under Never that could be written wrongly owes its example`(declaration: Swift.String, kind: Swift.String) {
            #expect(Self.value(declaration, kind: kind) == ["Either.value"])
        }

        @Test func `a member that no Never or a further constraint leaves open owes its example`() {
            let declaration = "var value: Right { get }"
            #expect(Self.value(declaration, requirements: []) == ["Either.value"])
            #expect(Self.value(declaration, requirements: ["Left == Int"]) == ["Either.value"])
            #expect(Self.value(declaration, requirements: ["Left == Never", "Right: Numeric"]) == ["Either.value"])
            #expect(Self.value(declaration, constraints: ["Right: Numeric"]) == ["Either.value"])
            #expect(Self.value(declaration, requirements: ["Left == Never", "Right == Never"]) == ["Either.value"])
        }
    }
#endif
