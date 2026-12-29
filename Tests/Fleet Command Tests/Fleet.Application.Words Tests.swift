#if Command
    import Lint
    import Lint_Place
    import Fleet
    import Rule_Linter_Rule_Naming
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command
    import Fleet_Policy

    @Suite(.tested) struct `Fleet.Application.Words Tests` {
        @Test(.tested)
        func `a word is printed with the members, labels, cases and types it replaces, or alone`() {
            let words: [Lint.Word] = [
                .init(meaning: "Do it", word: "`run()`", members: ["go", "exec"], labels: ["doing"], cases: ["done"], types: ["Doer"]),
                .init(meaning: "Say it", word: "`said`"),
            ]
            #expect(Fleet.Application.Words.lines(of: words) == ["Do it: `run()`; replaces go, exec, doing:, .done, Doer", "Say it: `said`"])
        }

        #if !os(Windows)
            @Test(.tested, .hang)
            func `rule codes words prints the fleet's words`() async throws {
                let printed = try await Fleet.Application.Stage().run("words").out
                #expect(printed == Fleet.Application.Words.lines(of: Lint.Word.fleet).map { "\($0)\n" }.joined())
            }
        #endif
    }
#endif
