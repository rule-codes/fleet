#if Command && !os(Windows)
    package import File_System
    import Fleet
    import Process
    import Testing

    import Fleet_Command

    package enum Script {
    }

    extension Script {
        package static func install(_ text: Swift.String, at path: File.Path) throws {
            let written = "mkdir -p \"${1%/*}\" && printf %s \"$2\" > \"$1\" && chmod +x \"$1\""
            let output = try Process.Spawn.run(.init(executable: "/bin/sh", arguments: ["-c", written, "sh", "\(path)", text], stdout: .pipe, stderr: .pipe))
            guard output.status == .exited(code: 0) else { throw Fleet.Error.process(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self)) }
        }

        package static func run(_ command: [Swift.String], in directory: File.Path) async throws -> Swift.String {
            let ran = try await Fleet.Application.Sweep.Lint.run(["env", "-C", "\(directory)"] + command)
            try #require(ran.code == 0, "\(command.joined(separator: " ")): \(ran.err)")
            return Swift.String(ran.out.filter { !$0.isWhitespace })
        }

        package static func commit(in directory: File.Path) async throws -> Swift.String {
            _ = try await Self.run(["git", "add", "."], in: directory)
            _ = try await Self.run(
                ["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "c"],
                in: directory
            )
            return try await Self.run(["git", "rev-parse", "HEAD"], in: directory)
        }
    }
#endif
