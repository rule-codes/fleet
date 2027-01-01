#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Policy
    import Testing

    @testable import Fleet_Command

    #if !os(Windows)
        extension Fleet.Application.Sweep.LintID {
            @Suite(.tested) struct Test {
                @Test(.hang)
                func `the id of a listing is printed, and a listing that cannot be read is an error`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let listing = "100644 blob aa\tPackage.swift\n100644 blob bb\tREADME.md\n"
                    try stage.write(listing, to: "tree")
                    let ended = try await stage.run("sweep", "lint-id", "--tree", "tree")
                    #expect(ended.out == Fleet::Fleet.Sweep.Lint.Identity.id(listing: listing, revisions: Fleet.Application.Version.revisions, rules: Fleet::Fleet.Policy.current.rules) + "\n")
                    #expect(ended.err.isEmpty)
                    let missing = try await stage.run("sweep", "lint-id", "--tree", "missing", exit: 2)
                    #expect(missing.out.isEmpty)
                    #expect(missing.err.hasPrefix("rule codes sweep lint-id: "))
                }
            }
        }
    #endif
#endif
