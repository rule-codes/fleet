#if Command
    import Fleet
    import SwiftParser
    import SwiftSyntax
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Text Tests` {
        typealias Text = Fleet.Trap.Text

        @Test func `code is quoted from its first letter to the end of its last word, and nothing before the file is`() {
            let text = Text("let first = 1")
            #expect(text.quoted(4, 4) == "first")
            #expect(text.quoted(0, 12) == "let first = 1")
            #expect(text.quoted(5, 6) == "ir")
            #expect(text.quoted(-1, 4).isEmpty)
            #expect(text.quoted(4, 2).isEmpty)
            #expect(text.quoted(40, 50).isEmpty)
        }

        @Test func `a position in the text is told by its line and column, and one before the text is the first`() {
            let text = Text("let a = 1\nlet b = 2\n")
            #expect(text.position(14) == (line: 2, column: 5))
            #expect(text.position(0) == (line: 1, column: 1))
            #expect(text.position(-3) == (line: 1, column: 1))
        }

        @Test func `the words from one position to another are the names that start there`() {
            let text = Text("let a = b + `c`")
            #expect(text.words(0, 15) == ["a", "b", "c"])
            #expect(text.words(5, 12) == ["b", "c"])
            #expect(text.words(5, 11) == ["b"])
            #expect(text.words(at: 99).isEmpty)
            #expect(Text("struct Row { let a = b }").words(at: 17) == ["a", "b"])
            #expect(Text("struct `Row` {}").name(at: 8) == "Row")
        }

        @Test func `each declaration around a position is told by its head`() {
            func outside(_ source: Swift.String) -> [Swift.String] { Text(source).outside(source.utf8.count - 4) }
            #expect(outside("actor Row<Cell> where Cell: Sendable { let a = 1 }") == ["actor Row <Cell> where Cell: Sendable", "let a = 1"])
            #expect(outside("struct Row { let a = 1, b = 2 }") == ["struct Row", "let"])
            #expect(outside("protocol Row { associatedtype Cell }") == ["protocol Row"])
            #expect(outside("enum Row { case one }") == ["enum Row"])
            #expect(outside("func row() { let a = 1 }").isEmpty)
        }

        @Test func `a property is told by the heads around it and its own text, and a position in none by an empty one`() {
            let text = Text("struct Row { let a = 1 }\n")
            #expect(text.property(at: 17) == ["struct Row", "let a = 1"])
            #expect(text.property(at: 24) == [""])
        }

        @Test func `a type is named by the last part of its name, without what it is made of`() {
            func names(_ type: Swift.String) -> [Swift.String] {
                Parser.parse(source: "let a: \(type)").statements.first?.item.as(VariableDeclSyntax.self)?.bindings.first?.typeAnnotation.map { Text.Shape.names(of: $0.type) } ?? []
            }
            #expect(names("Row") == ["Row"])
            #expect(names("Low.`Row`<Int>") == ["Row"])
            #expect(names("@Sendable Row") == ["Row"])
            #expect(names("Row & Low.Cell") == ["Row", "Cell"])
            #expect(names("(Row, Cell)").isEmpty)
        }
    }
#endif
