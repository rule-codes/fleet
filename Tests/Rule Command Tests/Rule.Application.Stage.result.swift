#if Command && !os(Windows)
    import Cardinal
    import Rule
    import Sweep

    @testable import Rule_Command

    extension Rule.Application.Stage {
        static func result(
            _ state: Sweep::Sweep.State,
            of name: Swift.String = "alpha",
            measured: Sweep::Sweep.Measurement? = .init(content: "c", beneath: [:], outside: [:], compiler: "s", machine: "m", check: "k"),
            attempts: [Sweep::Sweep.Attempt] = []
        ) -> Sweep::Sweep.Result {
            .init(name: name, owner: "rule-codes", state: state, detail: "its tests ended", part: "1", tests: 1, passed: 1, measurement: measured, attempts: attempts)
        }
    }
#endif
