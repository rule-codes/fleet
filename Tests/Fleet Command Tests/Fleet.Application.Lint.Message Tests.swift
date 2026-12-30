#if Command
    import File_System
    import Git
    import Git_Client
    import Process
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint {
        @Suite struct `Message Test` {
            static func run(_ arguments: [Swift.String], at directory: File.Path) throws {
                let output = try Process.Spawn.run(
                    .init(
                        executable: Git.Client.installed,
                        arguments: ["-c", "user.name=Rule Tests", "-c", "user.email=tests@example.com"] + arguments,
                        stdout: .pipe,
                        stderr: .pipe,
                        directory: directory
                    )
                )
                #expect(output.status == .exited(code: 0), "git \(arguments)")
            }

            @Test func `only the commits that are not on the remote are read`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-message-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-message-tests-"))
                defer { try? root.delete.recursive() }
                let upstream = File.Path("\(root.path)/upstream")
                let checkout = File.Path("\(root.path)/checkout")
                let git = Git.Client()
                try git.initialize(at: upstream, worktree: .created)
                try Self.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: upstream)
                let long = Swift.String(repeating: "x", count: 73)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", long], at: upstream)
                try Self.run(["clone", "--quiet", "\(upstream)", "\(checkout)"], at: File.Path("\(root.path)"))
                #expect(Fleet.Application.Lint.Message.unpushed(at: checkout, git: git).isEmpty)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", "fine\n\nbody"], at: checkout)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", long], at: checkout)
                let lines = Fleet.Application.Lint.Message.unpushed(at: checkout, git: git)
                #expect(lines.count == 1)
                #expect(lines.first?.contains("73 characters") == true)
                #expect(lines.first?.contains(Swift.String("\(try git.head(at: checkout))".prefix(12))) == true)
            }

            @Test func `a subject of 72 characters and a body of five lines pass`() {
                let subject = Swift.String(repeating: "x", count: 72)
                #expect(Fleet.Application.Lint.Message.faults(in: subject + "\n\n1\n2\n3\n4\n5\n").isEmpty)
            }

            @Test func `a long subject, a second line and a long body are each a fault`() {
                #expect(Fleet.Application.Lint.Message.faults(in: Swift.String(repeating: "x", count: 73)).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\nbody").count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n1\n2\n3\n4\n5\n6").count == 1)
            }

            @Test func `a message of white space has no fault, and a second line of white space is empty`() {
                #expect(Fleet.Application.Lint.Message.faults(in: " \n\n").isEmpty)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n \nbody").isEmpty)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\nbody\n1\n2\n3\n4").count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\nbody\n1\n2\n3\n4\n5").count == 2)
            }

            @Test func `where a line is asked, a commit holds it or the line of edits by hand`() {
                let line = "Generated-by: Claude Code"
                let hand = Fleet.Application.Lint.Message.hand
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\nbody\n\n\(line)\n", trailer: line).isEmpty)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n\(hand)", trailer: line).isEmpty)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject", trailer: line).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n\(line) 2", trailer: line).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: line, trailer: line).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n\(line)\n\(hand)", trailer: line).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\(line)", trailer: line).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject").isEmpty)
            }

            @Test func `the line that says who wrote a commit is no line of its body`() {
                let line = "Generated-by: Claude Code"
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n1\n2\n3\n4\n5\n\n\(line)", trailer: line).isEmpty)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n1\n2\n3\n4\n5\n6\n\n\(line)", trailer: line).count == 1)
                #expect(Fleet.Application.Lint.Message.faults(in: "subject\n\n1\n2\n3\n4\n5\n\n\(line)").count == 1)
            }

            @Test func `an unpushed commit without the asked line is a fault`() throws {
                let fixture = try Fleet.Application.Lint.Comparison.Test.Fixture()
                defer { try? fixture.root.delete.recursive() }
                let line = "Generated-by: Claude Code"
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", "said\n\n\(line)"], at: fixture.checkout)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", "unsaid"], at: fixture.checkout)
                let lines = Fleet.Application.Lint.Message.unpushed(at: fixture.checkout, git: Git.Client(), trailer: line)
                #expect(lines.count == 1)
                #expect(lines.first?.contains("who wrote it") == true)
                #expect(Fleet.Application.Lint.Message.unpushed(at: fixture.checkout, git: Git.Client()).isEmpty)
            }

            @Test func `a branch without an upstream is read from origin/main, and a folder that is no checkout has no commits`() throws {
                let fixture = try Fleet.Application.Lint.Comparison.Test.Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Self.run(["checkout", "--quiet", "--no-track", "-b", "other"], at: fixture.checkout)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", Swift.String(repeating: "x", count: 74)], at: fixture.checkout)
                let lines = Fleet.Application.Lint.Message.unpushed(at: fixture.checkout, git: Git.Client())
                #expect(lines.count == 1)
                #expect(lines.first?.hasSuffix("it is not pushed yet, so amend or rebase it") == true)
                #expect(Fleet.Application.Lint.Message.unpushed(at: fixture.root.path, git: Git.Client()).isEmpty)
            }
        }
    }
#endif
