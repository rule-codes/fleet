#if Command
    import File_System
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Outcome Tests` {
        static let source = """
            public enum Kit {
                public static func observe(isolation: isolated any Actor = #isolation) -> Int { 0 }
                public static func size() -> Int { 0 }
            }
            """

        static let file = File.Path.Component(unchecked: "Kit Allocations.swift")

        static func placed() throws -> (suite: Fleet.Counted.Suite, test: Swift.String, line: Swift.Int) {
            let plan = Fleet.Counted.plan(Fleet.Counted.declarations(in: source))
            let suite = Fleet.Counted.Suite(module: "Kit", imports: [], plan: plan)
            let test = try #require(plan.calls.first?.test)
            return (suite, test, try #require(suite.owners.first { $0.value == test }?.key))
        }

        @Test
        func `an error inside a macro's expansion is its call's, in either style of the compiler`() throws {
            let (suite, test, line) = try Self.placed()
            let message = "'nil' is not compatible with expected argument type 'any Actor'"
            let swift = """
                macro expansion #isolation:1:1: error: \(message)
                `- /tmp/Tests/Kit Allocations/Kit Allocations.swift:\(line):43: note: expanded code originates here
                """
            let llvm = """
                /tmp/swift-generated-sources/@__swiftmacro_1a_9isolationfMf_.swift:1:1: error: \(message)
                nil
                ^
                /tmp/Tests/Kit Allocations/Kit Allocations.swift:\(line):43: note: in expansion of macro 'isolation' here
                """
            for output in [swift, llvm] {
                let outcome = Fleet.Counted.Outcome.build(output, file: Self.file, suite: suite)
                #expect(outcome.failed == [test])
                #expect(outcome.messages[test] == message)
                #expect(!outcome.elsewhere)
            }
        }

        @Test
        func `an error in another file is no call's`() throws {
            let (suite, _, line) = try Self.placed()
            let output = """
                /tmp/Sources/Kit/Kit.swift:1:1: error: cannot find 'sise' in scope
                /tmp/Tests/Kit Allocations/Kit Allocations.swift:\(line):43: note: used here
                """
            let outcome = Fleet.Counted.Outcome.build(output, file: Self.file, suite: suite)
            #expect(outcome.failed.isEmpty)
            #expect(outcome.elsewhere)
        }

        @Test
        func `a test that waits outside its counted call is named as stuck, and is not counted`() throws {
            let (suite, test, _) = try Self.placed()
            #expect(suite.text.contains("asyncAfter(deadline: .now() + .seconds(90), execute: watch)"))
            let output = "Test \"\(test)\" started.\nstuck\t\(test)\t90\tKit\nstuck\tother()\t90\tKit\nstuck\telse\t90\tMall\n"
            let outcome = Fleet.Counted.Outcome.run(output, file: Self.file, suite: suite)
            #expect(outcome.stuck == [test, "other"])
            #expect(outcome.counted.isEmpty)
        }

        @Test
        func `a message holds no control character of the terminal it was written for`() throws {
            let (suite, test, line) = try Self.placed()
            let link = "\u{1B}]8;;https://docs.swift.org/x\u{1B}\\#Kind\u{1B}]8;;\u{07}"
            let output = "Kit Allocations.swift:\(line):1: error: \u{1B}[1mno such\u{1B}[0m \u{1B}[38;5;1~type\u{08} [\(link)]\u{1B}(B\r\n"
            let outcome = Fleet.Counted.Outcome.build(output, file: Self.file, suite: suite)
            #expect(outcome.messages[test] == "no such type [#Kind]")
        }
    }
#endif
