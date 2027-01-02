#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite
    struct `Fleet.Standard.Text.Rule Tests` {
        static func rules(_ text: Swift.String) -> [Swift.String] {
            Fleet.Standard.Text(text).clauses.map(\.id.description).filter { $0.hasPrefix("rule ") }.map { Swift.String($0.dropFirst(5)) }
        }

        @Test
        func `a rule that is a row of names is read where one of them is a rule`() {
            let text = """
                   JSON-text = ws value ws
                   ws = *( %x20 )
                   value = "a" / "b"
                   date            =   day month year
                   day             =   1*2DIGIT
                   line            =   word CRLF SP word
                   total = a handful of characters
                """
            #expect(Self.rules(text) == ["JSON-text", "ws", "value", "date", "day", "line"])
        }

        @Test
        func `a lone word or literal is a rule only where another rule leads to it`() {
            let text = """
                   cookie = name "=" value
                   name = token
                   nil = "NIL"
                   value = nil / 1*DIGIT
                   respond-async = "respond-async"
                   result = ""
                   key = "Jefe"
                   AA = A
                """
            #expect(Self.rules(text) == ["cookie", "name", "nil", "value", "respond-async"])
        }

        @Test
        func `a line of sample code or a formula is no rule`() {
            let text = """
                   Offset = StToNum(OffsetBits) // 0 <= OffSet <= 15
                   T = T(1) | T(2) | T(3) | ... | T(N)
                   EM = M || PS
                   u = u % p
                   value = (byte[0] << 8*(n-1)) | (byte[1] << 8*(n-2)) |
                   padLen = (index < 56) ? (56 - index) : (120 - index);
                   IKM = 0x000102030405060708090a0b0c0d0e0f
                   IV = DK<8..15>
                   state = constants | key | counter
                """
            #expect(Self.rules(text).isEmpty)
        }

        @Test
        func `the older notations of a grammar are read`() {
            let text = """
                   Forwarded   = 1#forwarded-element
                   parm    = filename-parm | disp-ext-parm
                   filename-parm = "filename" "=" value
                   <domain> ::= <subdomain> | " "
                   Extensions ::= SEQUENCE OF Extension
                """
            #expect(Self.rules(text) == ["Forwarded", "parm", "filename-parm", "domain"])
        }

        @Test
        func `a rule that goes on below its name is read with its next line`() {
            let text = """
                   sane-cookie-date  =
                       <IMF-fixdate, defined in [HTTP], Section 5.6.7>
                   mailbox = addr-spec            ; simple address
                           / phrase route-addr
                   atext =/ UTF8-non-ascii
                   empty =

                   Prose.
                """
            #expect(Self.rules(text) == ["sane-cookie-date", "mailbox", "atext"])
            #expect(Fleet.Standard.Text(text).clauses.first?.title == "sane-cookie-date = <IMF-fixdate, defined in [HTTP], Section 5.6.7>")
        }
    }
#endif
