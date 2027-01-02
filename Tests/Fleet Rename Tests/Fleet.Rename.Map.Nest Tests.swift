#if Command
    import Fleet
    import Fleet_Rename
    import Testing

    @Suite struct `Fleet.Rename.Map.Nest Tests` {
        static let map = """
            type: Old.Rule<Lint.Place> => Lint.Definition
            type: Old.Rule<Lint.Place>.Check => Rule.Check
            nest: Lint.Definition => Rule(_, statement, check)
            """

        @Test func `a type is renamed with its generic argument, in a type and in an expression`() throws {
            let map = try Fleet.Rename.Map(parsing: Self.map)
            let text = "let all: [Old.Rule<Lint.Place>] = Old.Rule<Lint.Place>.all\nlet check: Old.Rule<Lint.Place>.Check\n"
            #expect(map.source(text) == "let all: [Lint.Definition] = Lint.Definition.all\nlet check: Rule.Check\n")
        }

        @Test func `the arguments of an initializer move into the nested call, and one left out stays out`() throws {
            let map = try Fleet.Rename.Map(parsing: Self.map)
            let text = """
                extension Old.Rule<Lint.Place> {
                    static var odd: Self {
                        Self(
                            "odd",
                            statement: "a "
                                + "b",
                            applies: .always,
                            check: .none(why: "w"),
                            examples: []
                        )
                    }
                }
                """
            let expected = """
                extension Lint.Definition {
                    static var odd: Self {
                        Self(
                            Rule(
                                "odd",
                                statement: "a "
                                    + "b",
                                check: .none(why: "w")
                            ),
                            applies: .always,
                            examples: []
                        )
                    }
                }
                """
            #expect(map.source(text) == expected)
            #expect(map.source(expected) == expected)
        }

        @Test func `a call on one line is written on one line, and a call of another type stays`() throws {
            let map = try Fleet.Rename.Map(parsing: Self.map)
            #expect(
                map.source("let wanted = Old.Rule<Lint.Place>(\"w\", statement: \"s\", applies: .always, check: .wanted(issue: \"i\"))")
                    == "let wanted = Lint.Definition(Rule(\"w\", statement: \"s\", check: .wanted(issue: \"i\")), applies: .always)"
            )
            let other = "extension Other { static var odd: Self { Self(\"odd\", statement: \"s\") } }"
            #expect(map.source(other) == other)
        }

        @Test func `of two arguments under one label the first is the one that moves`() throws {
            let map = try Fleet.Rename.Map(parsing: Self.map)
            #expect(
                map.source("let odd = Old.Rule<Lint.Place>(\"a\", \"b\", statement: \"s\")")
                    == "let odd = Lint.Definition(Rule(\"a\", statement: \"s\"), \"b\")"
            )
        }

        @Test func `a nest line that names no call is an error`() {
            #expect(throws: Fleet.Error.self) { try Fleet.Rename.Map(parsing: "nest: A => Rule\n") }
        }
    }
#endif
