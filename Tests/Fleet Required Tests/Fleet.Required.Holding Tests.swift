#if Command
    import Fleet
    import Compiler
    import Compiler_Symbol
    import Compiler_Symbol_Index
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Holding Tests` {
        typealias Kit = `Fleet.Required.Package Tests`

        struct Member {
            let source: Swift.String
            let kind: Swift.String
            let name: Swift.String
            let conformance: Swift.String
        }

        static func asked(_ members: [Member], stored: Swift.String = "var entries: [Int]") -> [Swift.String] {
            let source = (["struct A {", stored] + members.map(\.source) + ["}"]).joined(separator: "\n")
            let first = stored.split(separator: "\n").count + 2
            var symbols = [Kit.symbol("s:3Kit1AV", "struct", "A", line: 1)]
            var relationships: [Compiler.Symbol.Relationship] = []
            var records: [Compiler.Symbol.Index.Occurrence] = []
            for (offset, member) in members.enumerated() {
                guard let number = Swift.UInt(exactly: first + offset) else { continue }
                let line = Text.Line.Number(number)
                let identifier = "s:3Kit1AV\(offset)"
                symbols.append(Kit.symbol(identifier, member.kind, "A.\(member.name)", line: line))
                relationships += [Kit.of(identifier, "s:3Kit1AV"), Kit.conforms("s:3Kit1AV", member.conformance, member.conformance)]
                let requirement = Compiler.Symbol.Index.Symbol(kind: .function, name: member.name, identifier: "\(member.conformance)\(offset)")
                records.append(Kit.use(identifier, line: line, roles: .definition, relations: [.init(roles: .override, symbol: requirement)]))
            }
            let report = Kit.report([Kit.file: source], symbols, relationships, records: [Kit.file: records])
            return report.obligations.map(\.declaration)
        }

        static func equal(_ body: Swift.String) -> Member {
            .init(source: "static func == (lhs: A, rhs: A) -> Bool { \(body) }", kind: "func.op", name: "==(_:_:)", conformance: "s:SQ")
        }

        static func hash(_ body: Swift.String) -> Member {
            .init(source: "func hash(into hasher: inout Hasher) { \(body) }", kind: "method", name: "hash(into:)", conformance: "s:SH")
        }

        static func less(_ body: Swift.String) -> Member {
            .init(source: "static func < (lhs: A, rhs: A) -> Bool { \(body) }", kind: "func.op", name: "<(_:_:)", conformance: "s:SL")
        }

        static func start(_ body: Swift.String) -> Member {
            .init(source: "var startIndex: Int { \(body) }", kind: "property", name: "startIndex", conformance: "s:Sl")
        }

        static func element(_ body: Swift.String) -> Member {
            .init(source: "subscript(position: Int) -> Int { \(body) }", kind: "subscript", name: "subscript(_:)", conformance: "s:Sl")
        }

        static func index(_ body: Swift.String) -> Member {
            .init(source: "func index(after i: Int) -> Int { \(body) }", kind: "method", name: "index(after:)", conformance: "s:Sl")
        }

        static func iterator(_ body: Swift.String) -> Member {
            .init(source: "func makeIterator() -> [Int].Iterator { \(body) }", kind: "method", name: "makeIterator()", conformance: "s:ST")
        }

        @Test(arguments: [
            [equal("lhs.entries == rhs.entries")], [hash("hasher.combine(entries)")], [hash("hasher.combine(self.entries)")],
            [start("entries.startIndex"), element("entries[position]"), index("entries.index(after: i)")], [iterator("entries.makeIterator()")],
        ])
        func `no law is asked of members that hand to the same conformance of the one stored property`(members: [Member]) {
            #expect(Self.asked(members) == [])
        }

        @Test(arguments: [
            equal("lhs.entries.count == rhs.entries.count"), equal("lhs.entries != rhs.entries"), equal("rhs.entries == lhs.entries"),
            equal("lhs.entries.sorted() == rhs.entries.sorted()"), hash("hasher.combine(entries.count)"), start("entries.startIndex + 1"),
            start("entries.endIndex"), start("0"), element("entries[position + 1]"), element("entries.reversed()[position]"),
            index("entries.index(after: i + 1)"), index("entries.index(before: i)"), iterator("entries.filter { $0 > 0 }.makeIterator()"),
        ])
        func `a law is asked of a member that changes, filters or offsets`(member: Member) {
            #expect(Self.asked([member]).count == 1)
        }

        @Test func `one member that changes keeps the law its conformance asks`() {
            let members = [Self.start("entries.startIndex"), Self.element("entries[position + 1]")]
            #expect(Self.asked(members) == ["A: s:Sl"])
        }

        @Test func `a law that holds another is asked when the other is`() {
            let members = [Self.equal("lhs.entries.count == rhs.entries.count"), Self.hash("hasher.combine(entries)")]
            #expect(Self.asked(members) == ["A: s:SQ", "A: s:SH"])
        }

        @Test(arguments: [
            "var entries: [Int]; var other: Int", "var entries: Lower.List", "var entries = [1]", "var entries: (Int, Int)", "var entries: Int?",
            "@Wrapped var entries: [Int]", "#if X\nvar entries: [Int]\n#endif", "lazy var entries: [Int]",
        ])
        func `a law is asked where the one stored property and its type are not sure`(stored: Swift.String) {
            #expect(Self.asked([Self.equal("lhs.entries == rhs.entries")], stored: stored) == ["A: s:SQ"])
        }

        @Test func `computed and static properties and observers do not count as stored`() {
            let stored = "@usableFromInline var entries: [Int] { didSet {} }\nvar count: Int { entries.count }\nstatic let none = 0"
            #expect(Self.asked([Self.equal("lhs.entries == rhs.entries")], stored: stored) == [])
        }

        @Test func `an order is handed on only to a stored type that has one`() {
            #expect(Self.asked([Self.less("lhs.entries < rhs.entries")]) == ["A: s:SL"])
            #expect(Self.asked([Self.less("lhs.entries < rhs.entries")], stored: "var entries: Int") == [])
            #expect(Self.asked([Self.less("rhs.entries < lhs.entries")], stored: "var entries: Int") == ["A: s:SL"])
        }
    }
#endif
