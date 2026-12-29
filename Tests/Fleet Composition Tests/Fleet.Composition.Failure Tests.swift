#if Command
    import Fleet
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Failure Tests` {
        static func failures(_ lines: [Swift.String]) throws -> [Fleet.Composition.Failure] {
            try Fleet.Composition([`Fleet.Composition Tests`.optics(), `Fleet.Composition Tests`.prisms()])
                .failures(in: lines.joined(separator: "\n"), root: "/fleet/composed")
        }

        static let crash = "swift-frontend -frontend -c /checkouts/prisms/Sources/Prism/Prism.swift"

        @Test func `a crash says so when its log gives no reason, and an error is no crash`() throws {
            let crashed = try Self.failures([Self.crash])
            #expect(crashed.map(\.message) == ["the compiler crashed on prisms/Sources/Prism/Prism.swift: swift-frontend crashed"])
            #expect(crashed.map(\.isCrash) == [true])
            #expect(try Self.failures(["/checkouts/prisms/Sources/Prism/Prism.swift:1:2: error: x"]).map(\.isCrash) == [false])
        }

        @Test func `a member keeps its first failure, and one outside every member or without a file is none`() throws {
            let failures = try Self.failures([
                "swift-frontend -frontend -c /elsewhere/Other.swift", "swift-frontend -frontend -c relative.swift",
                "swift-frontend -frontend -c -primary-file", "/checkouts/prisms/Sources/Prism/A.swift:1:2: error: first", Self.crash,
            ])
            #expect(failures.map(\.message) == ["prisms/Sources/Prism/A.swift:1:2: error: first"])
        }

        @Test func `the reason of a crash is looked for eight lines before it, not past another crash, and eighty after`() throws {
            let assertion = "Assertion failed: (a), function b"
            let filler = { Swift.Array(repeating: "x", count: $0) }
            func reason(_ lines: [Swift.String]) throws -> Swift.String? {
                try Self.failures(lines).first { "\($0.member)" == "prisms" }?.message.split(separator: ".swift: ").last.map(Swift.String.init)
            }
            #expect(try reason([assertion] + filler(7) + [Self.crash]) == assertion)
            #expect(try reason([assertion] + filler(8) + [Self.crash]) == "swift-frontend crashed")
            #expect(try reason([assertion, "swift-frontend -frontend -c /checkouts/optics/Sources/Lens/A.swift", Self.crash]) == "swift-frontend crashed")
            #expect(try reason([Self.crash] + filler(78) + ["Program crashed: Aborted"]) == "Program crashed: Aborted")
            #expect(try reason([Self.crash] + filler(79) + ["Program crashed: Aborted"]) == "swift-frontend crashed")
        }

        @Test func `the arguments of a command keep what quotes and backslashes hold together`() {
            #expect(Fleet.Composition.arguments(#"a "b c"d\ e  \"f"#) == ["a", "b cd e", "\"f"])
            #expect(Fleet.Composition.arguments("a ") == ["a"])
            #expect(Fleet.Composition.arguments("").isEmpty)
        }

        @Test func `an error before a file is turned round only where the file has a line and a column`() {
            #expect(Fleet.Composition.located("error: /a/B.swift:3:12 bad") == "/a/B.swift:3:12: error: bad")
            for line in ["error: /a/B.swift:3 bad", "error: /a/B.swift:3:12", "error: /a/B.swift bad", "error: no path"] {
                #expect(Fleet.Composition.located(line[...]) == line)
            }
        }

        @Test func `an error of a line without a column is no error of a file`() {
            #expect(Fleet.Composition.path(inError: "/a/B.swift:3:12: error: bad") == "/a/B.swift")
            #expect(Fleet.Composition.path(inError: "/a/B.swift:3: error: bad") == nil)
        }
    }
#endif
