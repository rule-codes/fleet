#if Command
    import NIST_FIPS_180
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Body Tests` {
        static func digests(_ text: Swift.String) -> [Swift.String?] {
            Fleet.Required.spans(in: text).map { $0.body?.digest.hex }
        }

        static let written = """
            @Test func `a word is found`() {
                let found = Words(["one", "two"]).find("two")
                #expect(found == 1)
            }
            """

        @Test func `the same body in two packages gives the same hash, under any name`() throws {
            let first = try #require(Self.digests(Self.written).first)
            let second = Self.digests(Self.written.replacing("a word is found", with: "the second word"))
            #expect(first != nil)
            #expect(second == [first])
        }

        @Test func `layout, a comment and a trailing comma keep the hash`() {
            let laid = """
                @Test
                func `a word is found`() {
                    // the second word
                    let found = Words([
                        "one",
                        "two",
                    ]).find("two")

                    #expect(found == 1)
                }
                """
            #expect(Self.digests(laid) == Self.digests(Self.written))
        }

        @Test func `the text keeps every comma but the one before a closing bracket`() {
            let text = "@Test func one() { let found = Words([\"one\", \"two\",], in: (1, 2,),).find(\"two\") }"
            #expect(Fleet.Required.spans(in: text).map(\.body?.tokens) == ["let found = Words ( [ \" one \" , \" two \" ] , in : ( 1 , 2 ) ) . find ( \" two \" )"])
        }

        @Test func `a comma that ends the body is kept`() {
            let text = "@Test func one() { compute(\"a text of more than forty letters\"), }"
            #expect(Fleet.Required.spans(in: text).map(\.body?.tokens) == ["compute ( \" a text of more than forty letters \" ) ,"])
        }

        @Test func `a body of exactly 40 characters has a hash, one of 39 has none`() {
            func body(_ count: Swift.Int) -> Swift.String? {
                Fleet.Required.spans(in: "@Test func one() { \(Swift.String(repeating: "a", count: count)) }").first?.body?.tokens
            }
            #expect(body(40)?.count == 40)
            #expect(body(39) == nil)
        }

        @Test func `another expected value changes the hash`() {
            #expect(Self.digests(Self.written.replacing("== 1", with: "== 2")) != Self.digests(Self.written))
        }

        @Test func `a body under 40 characters, and one of a helper, has none`() {
            let short = "@Test func `one`() { #expect(f() == 1) }"
            let helper = Self.written.replacing("@Test ", with: "")
            #expect(Self.digests(short) == [nil])
            #expect(Self.digests(helper) == [nil])
        }
    }
#endif
