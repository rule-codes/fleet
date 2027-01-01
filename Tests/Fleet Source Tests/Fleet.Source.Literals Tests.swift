#if Command
    import Byte
    import Fleet
    import Fleet_Source
    import Testing

    @Suite struct `Fleet.Source.Literals Tests` {
        static func escaped(_ text: Swift.String) -> Swift.String {
            Swift.String(decoding: Fleet.Source.Literals.escaped([Byte](utf8: text)), as: Swift.UTF8.self)
        }

        static func altered(_ before: Swift.String, to after: Swift.String) -> Swift.Bool {
            Fleet.Source.Literals.altered([Byte](utf8: before), to: [Byte](utf8: after))
        }

        @Test(arguments: [
            ("\u{AD}", "00AD"), ("\u{200B}", "200B"), ("\u{200C}", "200C"), ("\u{2060}", "2060"), ("\u{FEFF}", "FEFF"),
        ])
        func `an invisible character in a string is written as an escape`(character: Swift.String, code: Swift.String) {
            #expect(Self.escaped("let a = \"x\(character)y\" // é\n") == "let a = \"x\\u{\(code)}y\" // é\n")
            #expect(Self.escaped("let a = #\"x\(character)y\"#\n") == "let a = #\"x\\#u{\(code)}y\"#\n")
        }

        @Test func `an invisible character outside a string stays`() {
            #expect(Self.escaped("let a = 1 // x\u{200B}y\n") == "let a = 1 // x\u{200B}y\n")
            #expect(Self.escaped("let a = \"é\"\n") == "let a = \"é\"\n")
        }

        @Test func `a string inside an interpolation is escaped with the string around it`() {
            #expect(
                Self.escaped("let a = \"a\\(f(\"\u{200B}x\"))b\u{200B}\"\n") == "let a = \"a\\(f(\"\\u{200B}x\"))b\\u{200B}\"\n"
            )
        }

        @Test func `the lines of a long string keep their indentation`() {
            #expect(
                Self.escaped("let a = \"\"\"\n    x\u{AD} \\\n    y\n    \"\"\"\n") == "let a = \"\"\"\n    x\\u{00AD} \\\n    y\n    \"\"\"\n"
            )
        }

        @Test func `bytes that are no UTF-8 stay as they are`() {
            let bytes = Swift.Array(repeating: Byte(0xFF), count: 3) + [Byte](utf8: "let a = \"\u{200B}\"")
            #expect(Fleet.Source.Literals.escaped(bytes) == bytes)
        }

        @Test func `a string or a regular expression that changes or comes in is an alteration, and one that goes is none`() {
            let text = "let a = \"one\"\nlet b = \"two\\(a)\"\nlet c = /x+/\n"
            #expect(!Self.altered(text, to: text))
            #expect(!Self.altered(text, to: "let b = \"two\\(a)\"\n"))
            #expect(!Self.altered(text, to: "let c = /x+/\n"))
            #expect(Self.altered(text, to: "let a = \"One\"\n"))
            #expect(Self.altered(text, to: "let b = \"two\"\n"))
            #expect(Self.altered(text, to: "let c = /y+/\n"))
            #expect(Self.altered(text, to: "let b = \"two\\(a)\"\nlet a = \"one\"\n"))
            #expect(Self.altered(text, to: "let a = \"one\"\nlet d = \"one\"\n"))
        }

        @Test func `a string inside an interpolation is compared too`() {
            #expect(Self.altered("let a = \"\\(f(\"x\"))\"\n", to: "let a = \"\\(f(\"y\"))\"\n"))
            #expect(Self.altered("let a = /x/.f(\"x\")\n", to: "let a = /x/.f(\"y\")\n"))
        }
    }
#endif
