#if Command
    import Git
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Target Tests` {
        @Test func `a source file's tests are in the file of its name, in the same folder of the test tree`() {
            let target = Fleet.Required.Target(name: "Kit", directory: "Sources/Kit")
            #expect(target.place(of: "Sources/Kit/Text/Text.Line.swift") == "Tests/Kit Tests/Text/Text.Line Tests.swift")
            #expect(target.place(of: "Sources/Kit/Text.pop first.swift") == "Tests/Kit Tests/Text.pop first Tests.swift")
            #expect(target.place(of: "Sources/Kit Macros/Text.swift") == nil)
            #expect(target.place(of: "Sources/Kit/Texts/a.md") == nil)
            #expect(target.place(of: "Sources/Kit/A.swift", suffix: " Live Tests") == "Tests/Kit Live Tests/A Tests.swift")
        }
    }
#endif
