#if Command && !os(Windows)
    import Fleet
    import JSON
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Release.Evidence Tests` {
        typealias Evidence = Fleet.Application.Release.Evidence

        @Test(arguments: [
            ("GNU AFFERO GENERAL PUBLIC LICENSE\nVersion 3, 19 November 2007", "AGPL-3.0-only"),
            ("Apache License\nVersion 2.0, January 2004", "Apache-2.0"),
            ("Apache License\nVersion 2.0\n\n## Runtime Library Exception to the Apache 2.0 License", "Apache-2.0 WITH Swift-exception"),
            ("Permission is hereby granted, free of charge, to any person", "MIT"),
            ("Redistribution and use in source and binary forms. Neither the name of x", "BSD-3-Clause"),
        ])
        func `a licence is known by its words`(text: Swift.String, identifier: Swift.String) {
            #expect(Evidence.License.identifier(in: text) == identifier)
        }

        @Test(arguments: ["All rights reserved.", "Apache License, Version 1.1", ""])
        func `words that are no known licence name none`(text: Swift.String) {
            #expect(Evidence.License.identifier(in: text) == nil)
        }

        static let code = (1...9).map { "let value\($0) = \($0)" }.joined(separator: "\n")

        static func matches(_ text: Swift.String) -> [Evidence.Copies.Match] {
            let index = Evidence.Copies.Index([.init(name: "outside", version: "1.0.0", sha: "", files: [("a.swift", Evidence.Copies.lines(of: Self.code))])])
            return index.matches("own.swift", Evidence.Copies.lines(of: text))
        }

        @Test
        func `lines that stand in an outside source are found, whatever the spaces and comments between them`() {
            let text = "import X\n// a comment\n\n" + Self.code.split(separator: " ").joined(separator: "   ")
            let found = Self.matches(text)
            #expect(found.map(\.count) == [9])
            #expect(found.map(\.line) == [4])
            #expect(found.map(\.sourceLine) == [1])
        }

        @Test
        func `one line put in ends a copy, and a gap of a window or less within one does not`() {
            let lines = Self.code.split(separator: "\n")
            let twice = Self.matches(Self.code + "\nlet other = 0\n" + Self.code)
            #expect(twice.map(\.count) == [9, 9])
            #expect(twice.map(\.line) == [1, 11])
            #expect(twice.map(\.sourceLine) == [1, 1])
            let later = Self.matches("let other = 0\n" + lines.dropFirst(2).joined(separator: "\n"))
            #expect(later.map(\.count) == [7])
            #expect(later.map(\.line) == [2])
            #expect(later.map(\.sourceLine) == [3])
            #expect(later.map(\.source) == ["outside"])
            #expect(later.map(\.sourceFile) == ["a.swift"])
        }

        @Test
        func `a copy shorter than the window, or with other names, is not found`() {
            #expect(Self.matches((1...5).map { "let value\($0) = \($0)" }.joined(separator: "\n")) == [])
            #expect(Self.matches((1...9).map { "let other\($0) = \($0)" }.joined(separator: "\n")) == [])
        }

        @Test
        func `the history counts commits, authors and lines that name a tool, and states no more`() {
            let history = Evidence.History(
                log: "a\t2026-03-03T00:00:00Z\tClaude <x>\t\nClaude\t2026-02-02T00:00:00Z\t\t\nb\t2026-01-01T00:00:00Z\t\t",
                released: "2026-02-02T00:00:00Z"
            )
            #expect(history.commits == 3)
            #expect(history.authors == ["a": 1, "b": 1, "Claude": 1])
            #expect(history.named == 2)
            #expect(history.first == "2026-01-01T00:00:00Z")
        }

        @Test
        func `a plan writes the three records for each package of the release`() async throws {
            try await `Fleet.Application.Release Tests`.release { root, _ in
                try await `Fleet.Application.Release Tests`.plan(in: root)
                let bill = try JSON.parse(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/evidence/top/0.1.0/parts.spdx.json")))
                let names = (bill["packages"].array ?? []).map { Swift.String($0["name"]) }
                #expect(names == ["rule-codes/low", "rule-codes/middle", "rule-codes/top"])
                for file in ["copies.json", "authorship.md"] {
                    #expect(!(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/evidence/low/0.1.0/\(file)"))).isEmpty)
                }
            }
        }
    }
#endif
