#if Command
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Span Tests` {
        @Test func `a test's span holds its arguments and says whether it expects, refuses and compares`() {
            let spans = Fleet.Required.spans(
                in: """
                    @Suite struct `A Tests` {
                        @Test(arguments: [
                            (1, nil)
                        ]) func `one`(a: Int, b: Int?) { #expect(f(a) == b) }
                        @Test func `two`() { #expect(g() == "whole") }
                        func helper() {}
                    }
                    """
            )
            #expect(spans.map(\.name) == ["A Tests", "one", "two", "helper"])
            #expect(spans.map(\.role) == [.suite, .test, .test, .helper])
            #expect((spans[1].first, spans[1].last) == (2, 4))
            #expect(spans.map(\.expects) == [true, true, true, false])
            #expect(spans.map(\.refuses) == [true, true, false, false])
            #expect(spans.map(\.compares) == [true, false, true, false])
        }

        @Test(arguments: [
            ("#expect(a)", true, false), ("#require(a)", true, false), ("#warning(\"a\")", false, false), ("confirmation { a() }", true, false),
            ("Issue.record(a)", true, false), ("Log.record(a)", false, false), ("expectNoDifference(a, b)", true, false), ("Kit.assertInline(a)", true, false),
            ("assertSnapshot(of: a)", true, true), ("a.snapshot()", true, true), ("a()()", false, false),
            ("#expect(a == \"b\")", true, true), ("#expect(\"b\" == a)", true, true), ("#expect(a == [b])", true, true), ("#expect([b] == a)", true, true),
            ("#expect(a != \"b\")", true, false), ("#expect(a == b + \"c\")", true, false), ("#expect(a == 1, \"b\")", true, false),
        ])
        func `a call says whether a test expects something and compares the whole`(body: Swift.String, expects: Swift.Bool, compares: Swift.Bool) {
            let spans = Fleet.Required.spans(in: "@Test func one() { \(body) }")
            #expect(spans.map(\.expects) == [expects])
            #expect(spans.map(\.compares) == [compares])
        }

        @Test func `each declaration has a span, and only a test keeps its body`() {
            let text = """
                @Suite("a") class A {
                    init(b: Int) { compute(b, with: "a long text of forty letters") }
                    subscript(i: Int) -> Int { i }
                }
                @Testing.Test
                func `one two`() { compute(1, with: "a long text of forty letters") }
                actor B { @Test var c: Int }
                enum C { case a }
                """
            let spans = Fleet.Required.spans(in: text)
            #expect(spans.map(\.name) == ["A", "init", "subscript", "one two", "B", "c", "C"])
            #expect(spans.map(\.role) == [.suite, .helper, .helper, .test, .suite, .test, .helper])
            #expect(spans.map { [$0.first, $0.last] } == [[1, 4], [2, 2], [3, 3], [5, 6], [7, 7], [7, 7], [8, 8]])
            #expect(spans.map(\.line) == [1, 2, 3, 6, 7, 7, 8])
            #expect(spans.map { $0.body != nil } == [false, false, false, true, false, false, false])
        }
    }
#endif
