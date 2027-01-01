#if Command
    import Fleet
    import Fleet_Rename
    import Testing

    @Suite struct `Fleet.Rename.Map.Read Tests` {
        static let map = "member: Lint.Definition => rule(id, message)"

        @Test func `a member the compiler no longer finds is read through the one named`() throws {
            let map = try Fleet.Rename.Map(parsing: Self.map)
            let log = """
                /a/A.swift:1:20: error: value of type 'Lint.Definition' has no member 'id'
                /a/A.swift:2:29: \u{1B}[1;31merror: \u{1B}[0mtype 'Lint.Definition' has no member 'message'
                /a/A.swift:2:29: error: type 'Lint.Definition' has no member 'message'
                /a/A.swift:3:1: error: value of type 'Lint.Definition' has no member 'other'
                /a/A.swift:4:1: error: value of type 'Other' has no member 'id'
                """
            let reads = map.reads(in: log)
            #expect(reads.map(\.name) == ["id", "message"])
            #expect(reads.map { "\($0.path)" } == ["/a/A.swift", "/a/A.swift"])
            let text = "let a = definition.id\nlet b = Lint.Definition.`x`.message()\n"
            #expect(Fleet.Rename.Map.applied(reads, to: text) == "let a = definition.rule.id\nlet b = Lint.Definition.`x`.rule.message()\n")
        }
    }
#endif
