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
        static let readme = """
            ## What differs from swift-kit

            - allocates `Kit.Box.value()`: 3 against 2: the text is held ready.
            - allocates `Kit.Box.gone()`: 1 against 0: held ready.
            - allocates `Kit.Box.odd()`: three: held ready.
            - allocates `Kit.Box.far()` on windows: 1 against 0: held ready.
            """

        static var accepted: Fleet.Fork.Accepted { .init(readme: readme) }

        @Test
        func `a named call gets the stated count and a call not named gets none`() {
            var allowance = Fleet.Application.Allocations.Allowance(Self.accepted, on: .linux)
            #expect(allowance.stated(target: "Kit", call: "Box.value()", count: 3, original: .counted(2)) == 3)
            #expect(allowance.stated(target: "Kit", call: "Box.other()", count: 3, original: .counted(2)) == nil)
            #expect(
                allowance.failures == [
                    "README line 5: an allocates item is written ``- allocates `Module.name`: <held> against <original>: <cause>``: - allocates `Kit.Box.odd()`: three: held ready.",
                    "README line 4: no counted call is named `Kit.Box.gone()`",
                ]
            )
        }

        @Test
        func `a line whose call makes no more than the original is no longer needed`() {
            var allowance = Fleet.Application.Allocations.Allowance(Self.accepted, on: .linux)
            _ = allowance.stated(target: "Kit", call: "Box.value()", count: 2, original: .counted(2))
            #expect(allowance.failures.contains("README line 3: `Kit.Box.value()` no longer needs it: 2 allocations, the original 2"))
        }

        @Test
        func `a second line that states the count of one call is not needed`() {
            let readme = """
                ## What differs from swift-kit

                - allocates `Kit.Box.value()`: 3 against 2: the text is held ready.
                - allocates `Kit.Box.value()`: 4 against 2: stated again.
                """
            var allowance = Fleet.Application.Allocations.Allowance(.init(readme: readme), on: .linux)
            #expect(allowance.stated(target: "Kit", call: "Box.value()", count: 3, original: nil) == 3)
            #expect(allowance.failures == ["README line 4: line 3 already states the count of `Kit.Box.value()`"])
        }

        @Test
        func `a package that is no fork reads no item`() throws {
            let folder = "/tmp/rule-allocations-allowance-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(folder) }
            try Fleet.Application.Allocations.create(folder)
            try Fleet.Application.Rename.write(Self.readme, to: Fleet.Application.Compose.path("\(folder)/README.md"))
            var none = Fleet.Application.Allocations.Allowance(of: folder, isFork: false, on: .linux)
            #expect(none.stated(target: "Kit", call: "Box.value()", count: 3, original: nil) == nil)
            #expect(none.failures.isEmpty)
            var fork = Fleet.Application.Allocations.Allowance(of: folder, isFork: true, on: .linux)
            #expect(fork.stated(target: "Kit", call: "Box.value()", count: 3, original: nil) == 3)
        }
    }
#endif
