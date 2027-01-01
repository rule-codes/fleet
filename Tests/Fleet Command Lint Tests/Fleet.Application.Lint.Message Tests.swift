#if Command
    import Fleet_Command_Test_Support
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

            @Test func `the upstream's commits that a follow merged are not judged, and the fork's own are`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-message-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-message-tests-"))
                defer { try? root.delete.recursive() }
                let upstream = File.Path("\(root.path)/upstream")
                let checkout = File.Path("\(root.path)/checkout")
                let git = Git.Client()
                try git.initialize(at: upstream, worktree: .created)
                try Self.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: upstream)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", "first"], at: upstream)
                try Self.run(["clone", "--quiet", "\(upstream)", "\(checkout)"], at: File.Path("\(root.path)"))
                let long = Swift.String(repeating: "x", count: 74)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", long], at: upstream)
                try Self.run(["fetch", "--quiet", "\(upstream)", "main"], at: checkout)
                let tagged = try git.head("FETCH_HEAD", at: checkout)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", "the fork's own"], at: checkout)
                let message = Fleet.Application.Fork.Follow.message("2.0.0", "\(tagged)")
                try Self.run(["merge", "--quiet", "--no-ff", "--message", message, "\(tagged)"], at: checkout)
                #expect(Fleet.Application.Lint.Message.unpushed(at: checkout, git: git).isEmpty)
                try Self.run(["commit", "--allow-empty", "--quiet", "--message", Swift.String(repeating: "y", count: 73)], at: checkout)
                let lines = Fleet.Application.Lint.Message.unpushed(at: checkout, git: git)
                #expect(lines.count == 1)
                #expect(lines.first?.contains("73 characters") == true)
                try Self.run(["commit", "--amend", "--allow-empty", "--quiet", "--message", "fine"], at: checkout)
                try Self.run(["reset", "--quiet", "--hard", "HEAD~2"], at: checkout)
                try Self.run(["merge", "--quiet", "--no-ff", "--message", "Merge a branch", "\(tagged)"], at: checkout)
                #expect(Fleet.Application.Lint.Message.unpushed(at: checkout, git: git).count == 1)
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

            @Test func `a branch without an upstream is read from origin/main, and a folder that is no checkout has no commits`() throws {
                let fixture = try Fleet.Application.Lint.Comparison.Fixture()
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
