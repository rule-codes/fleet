#if Command
    import Fleet
    import Testing

    @testable import Fleet_Compare

    @Suite struct `Fleet.Compare.Source.Words Tests` {
        static func words(_ source: Swift.String) throws -> [Swift.String] {
            try #require(Fleet.Compare.Source(source).declarations.first).body.words
        }

        @Test(arguments: [
            ("func f(value: Int) { use(value) }", ["use", "(", "=0", ")"]),
            ("func f(_ value: Int) { use(value) }", ["use", "(", "=0", ")"]),
            ("func f() { { (value: Int) in value } }", ["{", "(", "=0", ":", "Int", ")", "in", "=0", "}"]),
            ("func f() { { value in value } }", ["{", "=0", "in", "=0", "}"]),
            ("func f<Element>() { Element.self }", ["=0", ".", "self"]),
        ])
        func `a name the declaration binds is written by the order of its use`(source: Swift.String, words: [Swift.String]) throws {
            #expect(try Self.words(source) == words)
        }

        @Test func `a binding that repeats a name of the outside binds nothing`() throws {
            #expect(try Self.words("func f() { if let value { use(value) } }") == ["if", "let", "value", "{", "use", "(", "value", ")", "}"])
            #expect(try Self.words("func f() { if let value = other { use(value) } }") == ["if", "let", "=0", "=", "other", "{", "use", "(", "=0", ")", "}"])
        }

        @Test func `the name of the type that declares is written as Self`() throws {
            #expect(try Self.words("extension Ring { func f() { Ring() } }") == ["Self", "(", ")"])
        }

        @Test(arguments: ["private(set)", "internal(set)"])
        func `a modifier that narrows only the setter leaves a member of a public extension public`(modifier: Swift.String) {
            let read = Fleet.Compare.Source("public extension A { \(modifier) var a: Int { get { 1 } set {} } }").declarations
            #expect(read.map(\.isPublic) == [true])
        }

        @Test func `a declaration under an else has an empty condition`() {
            let read = Fleet.Compare.Source("#if os(Linux)\nfunc a() {}\n#else\nfunc b() {}\n#endif\nfunc c() {}").declarations
            #expect(read.map(\.body.condition) == [["os(Linux)"], [""], []])
        }
    }
#endif
