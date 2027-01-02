#if Command
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.admitted Tests` {
        static let checked = """
            extension A {
                struct B: RawRepresentable {
                    let rawValue: String
                    init?(rawValue: String) {
                        guard Self.isToken(rawValue) else { return nil }
                        self.rawValue = rawValue
                    }
                }
            }
            """

        static func admitted(_ texts: Swift.String...) -> Swift.Set<Swift.String> {
            Fleet.Required.admitted(in: texts)
        }

        @Test(arguments: [
            "",
            "extension A.B { init(stringLiteral value: String) { precondition(Self.isToken(value), \"a token\"); self.rawValue = value } }",
            "extension B { init(_ text: String) { self.init(rawValue: text)! } }",
            "extension C.B { init(unchecked value: String) { self.rawValue = value } }",
        ])
        func `a type whose every initializer holds one check stores only what the check accepts`(other: Swift.String) {
            #expect(Self.admitted(Self.checked, other) == ["A.B"])
        }

        @Test(arguments: [
            "extension A.B { init(unchecked value: String) { self.rawValue = value } }",
            "extension B { private init(unchecked value: String) { self.rawValue = value } }",
            "extension A.B { init(stringLiteral value: String) { precondition(!value.isEmpty); self.rawValue = value } }",
            "extension A.B { init(_ value: String) { precondition(Self.isToken(value)); self.rawValue = value.lowercased() } }",
            "extension A.B { init(_ other: A.B) { self = other } }",
            "extension A.B: Codable {}",
            "@Memberwise extension A.B {}",
        ])
        func `a type that can hold what its check refuses is not admitted`(other: Swift.String) {
            #expect(Self.admitted(Self.checked, other) == [])
        }

        @Test(arguments: [
            "struct A { var rawValue: String; init?(rawValue: String) { guard f(rawValue) else { return nil }; self.rawValue = rawValue } }",
            "struct A { let rawValue: String; var x = 0; init?(rawValue: String) { guard f(rawValue) else { return nil }; self.rawValue = rawValue } }",
            "struct A { let rawValue: String; init?(rawValue: String) { guard f(rawValue) else { return nil }; self.rawValue = g(rawValue) } }",
            "struct A { let code: Int; var rawValue: String { \"\\(code)\" }; init?(rawValue: String) { guard let c = Int(rawValue) else { return nil }; self.code = c } }",
            "struct A { let rawValue: String }\nextension A { init?(rawValue: String) { guard f(rawValue) else { return nil }; self.rawValue = rawValue } }",
        ])
        func `a type that writes its own reading or printing, or leaves a way around its check, is not admitted`(text: Swift.String) {
            #expect(Self.admitted(text) == [])
        }
    }
#endif
