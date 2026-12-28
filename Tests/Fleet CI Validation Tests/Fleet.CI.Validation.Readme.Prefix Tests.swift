#if Command
    import Fleet
    import Testing

    @testable import Fleet_CI_Validation

    extension Fleet.CI.Validation.Readme {
        @Suite struct Prefix {
            @Suite struct Unit {}
        }
    }

    extension Fleet.CI.Validation.Readme.Prefix.Unit {
        @Test func `a prefix counts code points, not bytes`() {
            #expect(Fleet.CI.Validation.Readme.prefix("héllo wörld", 7) == "héllo w")
            #expect(Fleet.CI.Validation.Readme.prefix("日本語テキスト", 3) == "日本語")
            #expect(Fleet.CI.Validation.Readme.prefix("ab", 5) == "ab")
            #expect(Fleet.CI.Validation.Readme.prefix("e\u{301}x", 1) == "e")
        }
    }
#endif
