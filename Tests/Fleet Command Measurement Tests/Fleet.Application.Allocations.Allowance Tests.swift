#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Fleet_Fork
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations.Allowance Tests` {
        static let accepted = Fleet.Fork.Accepted(stated: [
            "allocates `Kit.Box.value()`: 3 against 2: the text is held ready.",
            "allocates `Kit.Box.gone()`: 1 against 0: held ready.",
            "allocates `Kit.Box.odd()`: three: held ready.",
            "allocates `Kit.Box.far()` on windows: 1 against 0: held ready.",
        ])

        @Test
        func `a named call gets the stated count and a call not named gets none`() {
            var allowance = Fleet.Application.Allocations.Allowance(Self.accepted, on: .linux)
            #expect(allowance.stated(target: "Kit", call: "Box.value()", count: 3, original: .counted(2)) == 3)
            #expect(allowance.stated(target: "Kit", call: "Box.other()", count: 3, original: .counted(2)) == nil)
            #expect(
                allowance.failures == [
                    "difference 3 in rule.codes' inventory: an allocates item is written ``allocates `Module.name`: <held> against <original>: <cause>``: allocates `Kit.Box.odd()`: three: held ready.",
                    "difference 2 in rule.codes' inventory: no counted call is named `Kit.Box.gone()`",
                ]
            )
        }

        @Test
        func `a line whose call makes no more than the original is no longer needed`() {
            var allowance = Fleet.Application.Allocations.Allowance(Self.accepted, on: .linux)
            _ = allowance.stated(target: "Kit", call: "Box.value()", count: 2, original: .counted(2))
            #expect(allowance.failures.contains("difference 1 in rule.codes' inventory: `Kit.Box.value()` no longer needs it: 2 allocations, the original 2"))
        }

        @Test
        func `a second line that states the count of one call is not needed`() {
            let twice = Fleet.Fork.Accepted(stated: ["allocates `Kit.Box.value()`: 3 against 2: held ready.", "allocates `Kit.Box.value()`: 4 against 2: again."])
            var allowance = Fleet.Application.Allocations.Allowance(twice, on: .linux)
            #expect(allowance.stated(target: "Kit", call: "Box.value()", count: 3, original: nil) == 3)
            #expect(allowance.failures == ["difference 2 in rule.codes' inventory: difference 1 already states the count of `Kit.Box.value()`"])
        }
    }
#endif
