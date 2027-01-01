#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Cardinal
    import Fleet
    import Sweep

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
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
