#if Command
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Source

    @Suite(.tested, .hang)
    struct `Fleet.Source.Application.Directive Tests` {
        typealias Application = Fleet.Source.Application

        static func mended(_ text: Swift.String, _ line: Swift.Int, _ rule: Swift.String = "a") -> Swift.String {
            Application.withoutSuperfluousDisables(text, [(line, rule)])
        }

        @Test(arguments: [Swift.Int.min, -1, 0, 2, .max])
        func `a line the file does not have changes nothing`(line: Swift.Int) {
            #expect(Self.mended("// swiftlint:disable:next a", line) == "// swiftlint:disable:next a")
        }

        @Test(arguments: [
            "let a = 1", "// a comment", "// swiftlint:disabled a", "// swiftlint:disable:all a", "// swiftlint:disable b", "swiftlint:disable a",
        ])
        func `a line without a directive for the rule stays`(line: Swift.String) {
            #expect(Self.mended("\(line)\nlet b = 2", 1) == "\(line)\nlet b = 2")
        }

        @Test(arguments: [":next", ":this", ":previous"])
        func `a directive for one line goes, and the enable below it stays`(modifier: Swift.String) {
            #expect(Self.mended("// swiftlint:disable\(modifier) a\n// swiftlint:enable a", 1) == "// swiftlint:enable a")
            #expect(Self.mended("let x = 1  // swiftlint:disable\(modifier) a", 1) == "let x = 1")
        }

        @Test
        func `an address in the line before the directive stays whole`() {
            #expect(Self.mended("let x = \"https://a.org\" // swiftlint:disable:this a", 1) == "let x = \"https://a.org\"")
        }

        @Test
        func `a directive for a region takes the rule out of the first enable that names it`() {
            #expect(
                Self.mended("// swiftlint:disable a b\nx\n// swiftlint:enable b\n// swiftlint:enable a b\n// swiftlint:enable a", 1)
                    == "// swiftlint:disable b\nx\n// swiftlint:enable b\n// swiftlint:enable a b\n// swiftlint:enable a"
            )
            #expect(
                Self.mended("// swiftlint:disable a\nx\n// swiftlint:enable b\n// swiftlint:enable a b\n// swiftlint:enable a", 1)
                    == "x\n// swiftlint:enable b\n// swiftlint:enable b\n// swiftlint:enable a"
            )
            #expect(Self.mended("// swiftlint:enable a\n// swiftlint:disable a\ny // swiftlint:enable a", 2) == "// swiftlint:enable a\ny")
        }

        @Test
        func `the reason under a directive goes with it, and the first line that is none ends it`() {
            #expect(
                Self.mended("// swiftlint:disable:next a\n  // REASON: one\n// REASON: two\nx\n// REASON: three", 1) == "x\n// REASON: three"
            )
            #expect(Self.mended("x // swiftlint:disable:this a\n// REASON: one", 1) == "x\n// REASON: one")
        }

        @Test
        func `two reports of one directive take out both rules, and a third finds nothing left`() {
            let text = "// swiftlint:disable:next a b\nx"
            #expect(Application.withoutSuperfluousDisables(text, [(1, "a"), (1, "b"), (1, "b")]) == "x")
        }

        static func report(_ fields: Swift.String) -> Swift.String { "[{\(fields)}]" }

        static let file = "\"file\": \"/w/A.swift\""

        @Test
        func `the rules of a report are those of each file under the folder, once and in order`() {
            let records = ["b", "a", "b"].map { "{\"rule_id\": \"\($0)\", \(Self.file)}" } + ["{\"rule_id\": \"c\", \"file\": \"/elsewhere/A.swift\"}"]
            #expect(Application.rules(in: "[\(records.joined(separator: ","))]", prefix: "/w/") == ["A.swift": ["a", "b"]])
        }

        @Test(arguments: ["no JSON", "{}", "[1]", report("\"rule_id\": \"a\""), report(file), report("\"rule_id\": 1, \(file)")])
        func `a report that is none names no rule`(output: Swift.String) {
            #expect(Application.rules(in: output, prefix: "/w/").isEmpty)
        }

        static func superfluous(rule: Swift.String = "\"superfluous_disable_command\"", line: Swift.String = "3", reason: Swift.String = "\"rule 'a' did\"") -> Swift.String {
            report("\"rule_id\": \(rule), \(file), \"line\": \(line), \"reason\": \(reason)")
        }

        @Test
        func `a superfluous directive is found with its line and rule`() {
            let found = Application.superfluousDisables(in: Self.superfluous(), prefix: "/w/")
            #expect(found.keys.map(\.self) == ["A.swift"])
            #expect(found["A.swift"]?.map(\.line) == [3] && found["A.swift"]?.map(\.rule) == ["a"])
            #expect(Application.superfluousDisables(in: Self.superfluous(), prefix: "/x/").isEmpty)
        }

        @Test(arguments: [
            "{}", "[1]", report(file), superfluous(rule: "\"other\""), superfluous(line: "\"3\""), superfluous(reason: "\"no rule\""),
            superfluous(reason: "\"an open 'quote\""), superfluous(reason: "\"an empty ''\""),
        ])
        func `a record that names no superfluous directive is passed over`(output: Swift.String) {
            #expect(Application.superfluousDisables(in: output, prefix: "/w/").isEmpty)
        }
    }
#endif
