#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Checkout {
        @Suite struct Test {
            @Test
            func `the branch is fetched when origin has it, and made new when it does not`() {
                let checkout = Fleet.Application.Sweep.Checkout(directory: "work/sweeps", branch: "sweeps")
                #expect(
                    checkout.commands(remote: true) == [
                        ["fetch", "-q", "origin", "sweeps:refs/remotes/origin/sweeps"],
                        ["worktree", "add", "-q", "-B", "sweeps", "work/sweeps", "origin/sweeps"],
                    ]
                )
                #expect(checkout.commands(remote: false) == [["worktree", "add", "-q", "--orphan", "-b", "sweeps", "work/sweeps"]])
            }

            #if !os(Windows)
                @Test(.hang)
                func `the branch is checked out where origin has it, and starts without history where it has not`() async throws {
                    let stage = try Fleet.Application.Stage()
                    _ = try await stage.repository("origin/records")
                    _ = try await stage.repository("here", origin: "\(stage.root)/origin/records")
                    let new = try await stage.run("sweep", "checkout", in: "here", environment: stage.redirected)
                    #expect(new.out == "sweeps is new at work/sweeps: origin does not have it\n")
                    #expect(try stage.exists("here/work/sweeps/.git"))
                    let taken = try await stage.run("sweep", "checkout", "--branch", "main", "--directory", "taken", exit: 1, in: "here", environment: stage.redirected)
                    #expect(taken.out == "::error::main could not be checked out at taken (git worktree add -q -B main taken origin/main)\n")
                    #expect(!taken.err.isEmpty)
                    let branched = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/origin/records", "branch", "records"])
                    try #require(branched.code == 0)
                    let held = try await stage.run("sweep", "checkout", "--branch", "records", "--directory", "held", in: "here", environment: stage.redirected)
                    #expect(held.out == "records checked out at held\n")
                }

                @Test(.hang)
                func `a branch whose name no program takes ends with the status 1 and the reason`() async throws {
                    let result = await #expect(processExitsWith: .exitCode(1), observing: [\.standardErrorContent]) {
                        try await Fleet.Instance.$current.withValue(.tested) {
                            var checkout = Fleet.Application.Sweep.Checkout(branch: "a\0b")
                            try await checkout.run()
                        }
                    }
                    let said = Swift.String(decoding: try #require(result).standardErrorContent, as: Swift.UTF8.self)
                    #expect(said.hasPrefix("rule codes sweep checkout: cannot run git ls-remote --exit-code origin refs/heads/a"))
                }
            #endif
        }
    }
#endif
