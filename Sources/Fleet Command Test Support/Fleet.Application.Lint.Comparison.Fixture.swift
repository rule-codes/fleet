#if Command
    package import File_System
    package import Git
    import Git_Client
    import Process
    import Fleet
    import Testing

    package import Fleet_Command

    extension Fleet.Application.Lint.Comparison {
        package struct Fixture {
            package let root: File.Directory
            package let checkout: File.Path
            package let base: Git.Object.ID

            package init() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-comparison-tests", key: "", suffix: "")
                root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-comparison-tests-"))
                let upstream = File.Path("\(root.path)/upstream")
                checkout = File.Path("\(root.path)/checkout")
                let git = Git.Client()
                try git.initialize(at: upstream, worktree: .created)
                try Self.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: upstream)
                try File.Directory(File.Path("\(upstream)/Nested")).create.recursive()
                try Self.write("let kept = 1\n", to: "Kept.swift", in: upstream)
                try Self.write("let gone = 1\n", to: "Gone.swift", in: upstream)
                try Self.write("let inner = 1\n", to: "Nested/Inner.swift", in: upstream)
                try Self.commit("start", at: upstream)
                try Self.run(["clone", "--quiet", "\(upstream)", "\(checkout)"], at: File.Path("\(root.path)"))
                base = try git.head(at: checkout)
            }

            package var upstream: File.Path {
                File.Path("\(root.path)/upstream")
            }

            package static func write(_ text: Swift.String, to name: Swift.String, in directory: File.Path) throws {
                let output = try Process.Spawn.run(
                    .init(
                        executable: "/bin/sh",
                        arguments: ["-c", "printf '%s' \"$0\" > \"$1\"", text, name],
                        stdout: .pipe,
                        stderr: .pipe,
                        directory: directory
                    )
                )
                #expect(output.status == .exited(code: 0), "write \(name)")
            }

            package static func commit(_ message: Swift.String, at directory: File.Path) throws {
                try run(["add", "--all"], at: directory)
                try run(["commit", "--quiet", "--message", message], at: directory)
            }

            package static func run(_ arguments: [Swift.String], at directory: File.Path) throws {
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
    }
#endif
