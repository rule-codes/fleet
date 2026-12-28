#if Command
    import File_System
    import Git
    import Git_Client
    import Process
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint {
        @Suite struct `Stale Test` {
            struct Fixture {
                let root: File.Directory
                let checkout: File.Path
                let older: Git.Object.ID
                let newer: Git.Object.ID

                init() throws {
                    let anchor = try File.Path.Temporary.deterministic(prefix: "rule-stale-tests", key: "", suffix: "")
                    root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-stale-tests-"))
                    let upstream = File.Path("\(root.path)/upstream")
                    checkout = File.Path("\(root.path)/checkout")
                    let git = Git.Client()
                    try git.initialize(at: upstream, worktree: .created)
                    try Self.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: upstream)
                    try Self.run(["commit", "--allow-empty", "--quiet", "--message", "older"], at: upstream)
                    older = try git.head(at: upstream)
                    try Self.run(["commit", "--allow-empty", "--quiet", "--message", "newer"], at: upstream)
                    newer = try git.head(at: upstream)
                    try Self.run(["clone", "--quiet", "\(upstream)", "\(checkout)"], at: File.Path("\(root.path)"))
                    try File.Directory(File.Path("\(checkout)/.build/release")).create.recursive()
                }

                var executable: File.Path {
                    File.Path("\(checkout)/.build/release/rule")
                }

                static func run(_ arguments: [Swift.String], at directory: File.Path) throws {
                    let output = try Process.Spawn.run(
                        .init(
                            executable: Git.Client.installed,
                            arguments: ["-c", "user.name=Rule Tests", "-c", "user.email=workspace@swift.institute"] + arguments,
                            stdout: .pipe,
                            stderr: .pipe,
                            directory: directory
                        )
                    )
                    #expect(output.status == .exited(code: 0), "git \(arguments)")
                }
            }

            @Test func `an executable built from an older commit than origin/main says so in one line`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let line = Fleet.Application.Lint.stale(
                    built: fixture.older.rawValue,
                    executable: fixture.executable,
                    git: Git.Client()
                )
                #expect(line?.contains(Swift.String("\(fixture.older)".prefix(12))) == true)
                #expect(line?.contains(Swift.String("\(fixture.newer)".prefix(12))) == true)
                #expect(line?.contains("1 commit behind") == true)
            }

            @Test func `an executable built at origin/main says nothing`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let line = Fleet.Application.Lint.stale(
                    built: fixture.newer.rawValue,
                    executable: fixture.executable,
                    git: Git.Client()
                )
                #expect(line == nil)
            }

            @Test func `the commits it is behind are counted, and a commit origin/main does not hold says nothing`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let upstream = File.Path("\(fixture.root.path)/upstream")
                try Fixture.run(["commit", "--allow-empty", "--quiet", "--message", "newest"], at: upstream)
                try Fixture.run(["fetch", "--quiet"], at: fixture.checkout)
                func line(_ built: Swift.String, _ executable: File.Path) -> Swift.String? {
                    Fleet.Application.Lint.stale(built: built, executable: executable, git: Git.Client())
                }
                let old = line(fixture.older.rawValue, fixture.executable)
                #expect(old?.contains(", 2 commits behind origin/main ") == true)
                #expect(old?.hasSuffix(" of its checkout \(try Fleet.Application.Compose.canonical(fixture.checkout)); rebuild it there") == true)
                try Fixture.run(["checkout", "--quiet", "--orphan", "other"], at: fixture.checkout)
                try Fixture.run(["commit", "--allow-empty", "--quiet", "--message", "other"], at: fixture.checkout)
                #expect(line(try Git.Client().head(at: fixture.checkout).rawValue, fixture.executable) == nil)
                #expect(line("0123456789abcdef0123456789abcdef01234567", fixture.executable) == nil)
                #expect(line(fixture.older.rawValue, "rule") == nil)
                #expect(line(fixture.older.rawValue, "/rule") == nil)
                try Fixture.run(["update-ref", "-d", "refs/remotes/origin/main"], at: fixture.checkout)
                #expect(line(fixture.older.rawValue, fixture.executable) == nil)
            }

            @Test func `an executable outside a checkout says nothing`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let outside = File.Path("\(fixture.root.path)/bin")
                try File.Directory(outside).create.recursive()
                let line = Fleet.Application.Lint.stale(
                    built: fixture.older.rawValue,
                    executable: File.Path("\(outside)/rule"),
                    git: Git.Client()
                )
                #expect(line == nil)
                #expect(Fleet.Application.Lint.stale(built: "", executable: fixture.executable, git: Git.Client()) == nil)
            }
        }
    }
#endif
