#if Command && !os(Windows)
    import File_System
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Policy
    import Fleet_Policy_Test_Support
    import Fleet_Sweep
    import Git
    import JSON
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Release.Evidence Tests` {
        typealias Evidence = Fleet.Application.Release.Evidence

        @Test(arguments: [
            ("GNU AFFERO GENERAL PUBLIC LICENSE\nVersion 3, 19 November 2007", "AGPL-3.0-only"),
            ("Apache License\nVersion 2.0, January 2004", "Apache-2.0"),
            ("Apache License\nVersion 2.0\n\n## Runtime Library Exception to the Apache 2.0 License", "Apache-2.0 WITH Swift-exception"),
            ("Permission is hereby granted, free of charge, to any person", "MIT"),
            ("Redistribution and use in source and binary forms. Neither the name of x", "BSD-3-Clause"),
            ("Redistribution and use in source and binary forms, with or without modification", "BSD-2-Clause"),
            ("GNU LESSER GENERAL PUBLIC LICENSE\nVersion 3, 29 June 2007", "LGPL-3.0-only"),
            ("GNU GENERAL PUBLIC LICENSE\nVersion 3, 29 June 2007", "GPL-3.0-only"),
            ("GNU GENERAL PUBLIC LICENSE\nVersion 2, June 1991", "GPL-2.0-only"),
            ("Mozilla Public License Version 2.0", "MPL-2.0"),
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
        func `the statement names authors with the most commits first, and a line without a date is no commit`() throws {
            let history = Evidence.History(log: "b\t2026-03-03T00:00:00Z\t\t\nnoise\na\t2026-02-02T00:00:00Z\t\t\nb\t2026-01-01T00:00:00Z\t\t", released: "2026-03-03T00:00:00Z")
            #expect(history.commits == 3)
            let part = try Evidence.Part(owner: "rule-codes", name: "low", version: "0.1.0", sha: "abc", checkout: "/absent", isReleased: true)
            #expect(history.statement(of: part).contains("Names Git records as authors, with their commits: b (2), a (1)."))
        }

        @Test(Fleet.Policy.Bound(.acme(identity: .init(commit: .init(rawValue: "0123456789012345678901234567890123456789")))))
        func `a part the release does not name is listed as unread, under an identifier without a slash`() throws {
            let part = Evidence.Part(
                owner: "rule-codes",
                name: "top",
                version: "0.1.0",
                sha: "abc",
                checkout: "/absent",
                isReleased: true,
                dependencies: ["other/gone"]
            )
            let history = Evidence.History(log: "", released: "2026-03-03T00:00:00Z")
            let bill = try JSON.parse(try Evidence.Bill.text(of: part, among: [part.key: part], history: history))
            #expect((bill["creationInfo"]["creators"].array ?? []).map { Swift.String($0) } == ["Tool: rule-0123456789012345678901234567890123456789"])
            #expect((bill["packages"].array ?? []).map { Swift.String($0["name"]) } == ["other/gone", "rule-codes/top"])
            let gone = try #require((bill["packages"].array ?? []).first { Swift.String($0["name"]) == "other/gone" })
            #expect(Swift.String(gone["SPDXID"]) == "SPDXRef-Package-other-gone")
            #expect(Swift.String(gone["downloadLocation"]) == "NOASSERTION")
            #expect(Swift.String(gone["licenseDeclared"]) == "NOASSERTION")
            #expect(Swift.String(gone["licenseComments"]) == "the list of this release does not name this package, so it was not read")
        }

        @Test(Fleet.Policy.Bound(.acme(identity: .init(commit: .init(rawValue: "0123456789012345678901234567890123456789")))))
        func `a copy is listed with the source it was compared with and the tool that looked`() throws {
            let lines = Evidence.Copies.lines(of: Self.code)
            let index = Evidence.Copies.Index([.init(name: "outside", version: "1.0.0", sha: "def", files: [("a.swift", lines)])])
            let part = Evidence.Part(owner: "rule-codes", name: "top", version: "0.1.0", sha: "abc", checkout: "/absent", isReleased: true, dependencies: [])
            let written = try JSON.parse(try index.text(of: part))
            #expect((written["compared"].array ?? []).map { Swift.String($0["name"]) } == ["outside"])
            #expect((written["compared"].array ?? []).map { Swift.Int($0["lines"]) } == [9])
            #expect(Swift.String(written["tool"]["commit"]) == "0123456789012345678901234567890123456789")
            let match = try #require(index.matches("own.swift", lines).first).json
            #expect([Swift.String(match["file"]), Swift.String(match["source"]), Swift.String(match["source file"])] == ["own.swift", "outside", "a.swift"])
            #expect([Swift.Int(match["line"]), Swift.Int(match["lines"]), Swift.Int(match["source line"])] == [1, 9, 1])
        }

        @Test
        func `a source names its files from its folder, however the folder is written`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("let a = 1\n", to: "outside/a.swift")
            let source = try Evidence.Copies.Source(name: "outside", version: "", sha: "", under: "\(stage.root)//outside")
            #expect(source.files.map(\.path) == ["a.swift"])
        }

        @Test
        func `a plan compares with a package from outside and with the folders given to it`() async throws {
            try await `Fleet.Application.Release Tests`.release { root, _ in
                let copied = Self.code + "\n"
                try await `Fleet.Application.Release Tests`.Commands.change("low", in: root, ["Sources/low_module/copied.swift": copied])
                _ = try await Script.package("outer", taking: "", in: "\(root)/site/other")
                try Fleet.Application.Compose.write(copied, at: "\(root)/site/other/outer/Sources/outer_module/copied.swift")
                let sha = try await Script.commit(in: "\(root)/site/other/outer")
                try Fleet.Application.Compose.make("\(root)/against/pasted")
                try Fleet.Application.Compose.write(copied, at: "\(root)/against/pasted/p.swift")
                let list = try Fleet.Application.Release.list(at: "\(root)/list.json")
                let entries =
                    list.entries + [try Sweep::Sweep.List.Entry(json: .object([("name", .string("other/outer")), ("sha", .string(sha)), ("role", .string("package"))]))]
                let derived = try await Fleet.Application.Release.Derived(list, in: root, site: "\(root)/site")
                try await Evidence.write(for: derived.steps, of: try .init(entries), in: root, site: "\(root)/site", against: "\(root)/against")
                let written = try JSON.parse(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/evidence/low/0.1.0/copies.json")))
                #expect((written["compared"].array ?? []).map { Swift.String($0["name"]) } == ["other/outer", "pasted"])
                #expect((written["matches"].array ?? []).map { Swift.String($0["source"]) } == ["other/outer"])
            }
        }

        @Test
        func `a plan whose records cannot be written is no plan`() async throws {
            try await `Fleet.Application.Release Tests`.release { root, _ in
                let absent = Swift.String(repeating: "0", count: 40)
                let outer = try Sweep::Sweep.List.Entry(json: .object([("name", .string("other/outer")), ("sha", .string(absent)), ("role", .string("package"))]))
                let entries = try Fleet.Application.Release.list(at: "\(root)/list.json").entries + [outer]
                try `Fleet.Application.Release Tests`.Commands.list(entries, in: root)
                await #expect(throws: Fleet::Fleet.Error.self) { try await `Fleet.Application.Release Tests`.plan(in: root) }
                #expect(!File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/plan.json")))
            }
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
