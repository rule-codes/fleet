#if Command
    import Fleet
    import Path
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Node Tests` {
        typealias Node = Fleet.Trap.Node

        @Test func `a text that is not JSON is no tree`() {
            #expect(throws: Fleet.Error.self) { try Node.read("{\"_kind\"") }
        }

        @Test(arguments: ["[1]", "{}", "{\"_kind\": 3}"]) func `a tree that names no kind has none`(_ text: Swift.String) throws {
            let node = try Node.read(text)
            #expect(node.kind.isEmpty)
            #expect(node.children.isEmpty)
        }

        @Test func `each value is kept as what it is, under its key`() throws {
            let node = try Node.read(
                #"{"_kind": "call_expr", "type": "Si", "implicit": true, "nothrow": false, "at": 3, "args": ["", "by"], "fn": {"_kind": "a"}, "all": [{"_kind": "b"}, {"_kind": "c"}], "captures": [{"_kind": "d"}]}"#
            )
            #expect(node.kind == "call_expr")
            #expect(node.texts == ["type": "Si", "args": "_:by:"])
            #expect(node.flags == ["implicit"])
            #expect(node.numbers == ["at": 3])
            #expect(node.parts.map(\.key) == ["fn", "all", "all"])
            #expect(node.all("all").map(\.kind) == ["b", "c"])
        }

        @Test func `a generic signature gives the protocols it demands, and one without demands none`() throws {
            let node = try Node.read(#"{"_kind": "func_decl", "generic_signature": {"generic_reqs": [{"first_type": "x", "protocol": "SQ"}, {"first_type": "x"}]}}"#)
            #expect(node.demands == ["x": ["SQ"]])
            #expect(try Node.read(#"{"_kind": "func_decl", "generic_signature": {}}"#).demands.isEmpty)
        }

        @Test func `a reference stands for the types the compiler names, and for none where it names none`() throws {
            func stands(_ substitutions: Swift.String) throws -> [Swift.String: Swift.String] {
                try Node.read("{\"_kind\": \"decl_ref\", \"substitutions\": {\(substitutions)}}").stands
            }
            #expect(try stands(#""substitutions": [{"generic_param": "$sxD", "replacement_type": "$sSiD"}, {"generic_param": "$sq_D"}]"#) == ["x": "$sSiD"])
            #expect(try stands("").isEmpty)
        }

        @Test func `a source file knows its path, and another node has none`() throws {
            #expect(try Node.read(#"{"_kind": "source_file", "filename": "Sources/a.swift"}"#).path == "Sources/a.swift")
            #expect(try Node.read(#"{"_kind": "brace_stmt"}"#).path == nil)
        }

        @Test func `a reference without a name or a symbol has an empty one, and a node without a declaration refers to nothing`() throws {
            let named = try #require(try Node.read(#"{"_kind": "declref_expr", "decl": {"base_name": "a"}}"#).reference)
            #expect(named == ("a", ""))
            let known = try #require(try Node.read(#"{"_kind": "declref_expr", "decl": {"decl_usr": "s:1a"}}"#).reference)
            #expect(known == ("", "s:1a"))
            #expect(try Node.read(#"{"_kind": "declref_expr"}"#).reference == nil)
        }
    }
#endif
