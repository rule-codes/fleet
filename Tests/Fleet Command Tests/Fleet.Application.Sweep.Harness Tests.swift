#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Harness {
        @Suite struct Test {
            @Test
            func `renames given in place of a file are one a line`() {
                #expect(Fleet.Application.Sweep.Harness.renames("module: A => B; product: C => D") == "module: A => B\nproduct: C => D\n")
                #expect(Fleet.Application.Sweep.Harness.renames("work/map.txt") == nil)
                #expect(Fleet.Application.Sweep.Harness.renames("") == nil)
            }
        }
    }
#endif
