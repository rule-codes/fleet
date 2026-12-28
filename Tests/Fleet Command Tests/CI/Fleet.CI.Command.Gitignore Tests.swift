#if Command
    import Fleet
    import Fleet_Command
    import Testing

    @testable import Fleet_CI_Canon

    enum `Fleet.CI.Command.Gitignore Tests` {}

    extension `Fleet.CI.Command.Gitignore Tests` {
        @Suite
        struct Test {
            static let terminator = Fleet.CI.Canon.Gitignore.terminator
            static let canon =
                "# CANONICAL\n/*\n!/Sources/\n"
                + Fleet.CI.Canon.Gitignore.Capability.block
                + "\(terminator)\n"

            @Suite
            struct Unit {
                @Test func `render command parses exact policy inputs`() throws {
                    #expect(
                        try Fleet.CI.Command.Gitignore.parse([
                            "render-gitignore", "--canon", "canon.txt", "--target", ".gitignore",
                        ]) == .render(canon: "canon.txt", target: ".gitignore")
                    )
                }

                @Test func `renderer emits only complete canonical bytes`() throws {
                    let rendered = try Fleet.CI.Command.Gitignore.render(
                        canon: `Fleet.CI.Command.Gitignore Tests`.Test.canon,
                        target: "# tail\n"
                    )
                    #expect(rendered == `Fleet.CI.Command.Gitignore Tests`.Test.canon)
                    #expect(!rendered.contains("# tail"))
                }
            }

            @Suite
            struct `Edge Case` {
                @Test func `malformed command refuses before evaluation`() {
                    #expect(
                        throws: Fleet.CI.Command.Gitignore.Error
                            .missingRequiredArgument("--canon")
                    ) {
                        _ = try Fleet.CI.Command.Gitignore.parse([
                            "render-gitignore", "--target", ".gitignore",
                        ])
                    }
                }
            }
        }
    }
#endif
