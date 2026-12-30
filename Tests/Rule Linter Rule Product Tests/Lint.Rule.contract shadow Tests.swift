#if Command
    import Lint
    import Lint_Place
    import Lint_Rule
    import Rule_Linter_Rule_Product
    import Testing

    extension `Lint.Rule Tests` {
        @Suite
        struct `contract shadow Tests` {
            @Test
            func `a type that repeats every operation of a contract is flagged, and one that lacks an operation is not`() {
                let observation = Lint.Rule.`contract shadow`.observation(
                    """
                    @Interface struct Client { protocol Interface { func a(); func b(x: Int); var c: Int { get } }; var a: () -> Void; var b: () -> Void }
                    @Interface struct Small { protocol Interface { func z() } }
                    enum Route { case a, b; case d }
                    enum Half { case a }
                    enum Tiny { case z }
                    struct Live { var a: () -> Void; let b: @Sendable () -> Void }
                    struct Dead { var a: () -> Void, b: Int }
                    struct Mixed { var a: () -> Void; var (b, c): (Int, Int); var d = 1; func b() {} }
                    """,
                    at: "Sources/Census/A.swift"
                )
                #expect(observation.applicability == .applicable)
                #expect(
                    observation.findings.differing(from: [
                        (3, "`Route` repeats the operations of `Client`"),
                        (6, "`Live` repeats the operations of `Client`"),
                    ]) == []
                )
            }

            @Test
            func `of two contracts with the same operations the first by name is reported, and a nested type is measured`() {
                let observation = Lint.Rule.`contract shadow`.observation(
                    """
                    @Interface struct Zeta { protocol Interface { func a(); func b() } }
                    @Interface struct Alpha { protocol Interface { func a(); func b() } }
                    struct Outer { enum Route { case a, b } }
                    """,
                    at: "Sources/Census/A.swift"
                )
                #expect(observation.applicability == .applicable)
                #expect(
                    observation.findings.differing(from: [
                        (3, "`Route` repeats the operations of `Alpha`")
                    ]) == []
                )
            }

            @Test
            func `without a contract nothing is a shadow`() {
                let observation = Lint.Rule.`contract shadow`.observation(
                    """
                    enum Route { case a, b }
                    """,
                    at: "Sources/Census/A.swift"
                )
                #expect(observation.applicability == .applicable)
                #expect(observation.findings.map(\.message) == [])
            }

            @Test
            func `the controls hold`() {
                for outcome in Lint.Rule.`contract shadow`.outcomes() {
                    #expect(outcome.holds, "\(outcome)")
                }
            }
        }
    }
#endif
