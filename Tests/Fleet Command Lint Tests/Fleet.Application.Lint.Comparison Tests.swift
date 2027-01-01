#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import Git_Client
    import Process
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Comparison {
        @Suite struct Test {
            @Test func `a committed file that is not pushed is changed`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("let kept = 2\n", to: "Kept.swift", in: fixture.checkout)
                try Fixture.commit("mine", at: fixture.checkout)
                let comparison = try Fleet.Application.Lint.Comparison(at: fixture.checkout, git: Git.Client())
                #expect(comparison.base == fixture.base)
                #expect(comparison.files == ["Kept.swift"])
                #expect(!comparison.removed)
            }

            @Test func `uncommitted and new files are changed, and a deleted one is not listed`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("let kept = 2\n", to: "Kept.swift", in: fixture.checkout)
                try Fixture.write("let new = 1\n", to: "New.swift", in: fixture.checkout)
                try Fixture.write("notes\n", to: "Notes.md", in: fixture.checkout)
                try Fixture.run(["rm", "--quiet", "Gone.swift"], at: fixture.checkout)
                let comparison = try Fleet.Application.Lint.Comparison(at: fixture.checkout, git: Git.Client())
                #expect(comparison.files == ["Kept.swift", "New.swift"])
                #expect(comparison.removed)
            }

            @Test func `what another session pushed and the branch merged is not changed`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("let kept = 2\n", to: "Kept.swift", in: fixture.checkout)
                try Fixture.commit("mine", at: fixture.checkout)
                try Fixture.write("let theirs = 1\n", to: "Theirs.swift", in: fixture.upstream)
                try Fixture.commit("theirs", at: fixture.upstream)
                try Fixture.run(["pull", "--quiet", "--no-rebase", "--no-edit"], at: fixture.checkout)
                let comparison = try Fleet.Application.Lint.Comparison(at: fixture.checkout, git: Git.Client())
                #expect(comparison.files == ["Kept.swift"])
            }

            @Test func `a package in a folder of its repository compares its own files`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("let kept = 2\n", to: "Kept.swift", in: fixture.checkout)
                try Fixture.write("let inner = 2\n", to: "Nested/Inner.swift", in: fixture.checkout)
                try Fixture.commit("mine", at: fixture.checkout)
                let comparison = try Fleet.Application.Lint.Comparison(
                    at: File.Path("\(fixture.checkout)/Nested"),
                    git: Git.Client()
                )
                #expect(comparison.files == ["Inner.swift"])
            }

            @Test func `a checkout without origin/main is unmeasured`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.run(["update-ref", "-d", "refs/remotes/origin/main"], at: fixture.checkout)
                #expect {
                    _ = try Fleet.Application.Lint.Comparison(at: fixture.checkout, git: Git.Client())
                } throws: { error in
                    "\(error)".hasPrefix("UNMEASURED: ")
                }
            }

            @Test func `an empty selection says what it compared with and claims no check`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let comparison = try Fleet.Application.Lint.Comparison(at: fixture.checkout, git: Git.Client())
                #expect(comparison.files.isEmpty)
                let line = comparison.empty(subject: "owner/name@1")
                #expect(line.contains("no Swift file differs from origin/main at \("\(fixture.base)".prefix(12))"))
                #expect(!line.contains("would pass"))
            }

            @Test func `a committed file that a repair changed is named as still to commit`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let git = Git.Client()
                let before = try git.status(at: fixture.checkout)
                try Fixture.write("let kept = 3\n", to: "Kept.swift", in: fixture.checkout)
                let lines = Fleet.Application.Lint.Comparison.pending(
                    try git.status(at: fixture.checkout),
                    before: before,
                    package: ""
                )
                #expect(lines.count == 1)
                #expect(lines.first?.contains("Kept.swift") == true)
            }
        }
    }
#endif
