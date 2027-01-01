#if Command && !os(Windows)
    import Environment
    package import File_System
    import Process
    import Process_Current
    import Fleet
    import Testing

    #if canImport(Glibc)
        import Glibc
    #else
        import Darwin
    #endif

    import Fleet_Command

    extension Fleet.Application.Stage {
        package static func capture(into path: File.Path) throws {
            for (descriptor, name) in [(Swift.Int32(1), "\(path).out"), (2, "\(path).err")] {
                let file = unsafe open(name, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
                try #require(file >= 0)
                try #require(dup2(file, descriptor) == descriptor)
            }
        }

        package static func enter(_ root: Swift.String, _ stated: [Swift.String: Swift.String] = [:], in directory: File.Path? = nil) throws {
            let bin = "\(root)/bin"
            _ = try Process.Spawn.run(.init(executable: "/bin/sh", arguments: ["-c", install], directory: Fleet.Application.Compose.path(bin)))
            for name in ["CI", "GITHUB_OUTPUT", "GITHUB_REPOSITORY", "GH_TOKEN"] { try Environment.write.unset(name) }
            try Environment.write("PATH", to: "\(bin):\(Environment.read("PATH") ?? "/usr/bin:/bin")")
            try Environment.write("TMPDIR", to: root)
            for (name, value) in stated { try Environment.write(name, to: value) }
            if let directory {
                let isThere = unsafe chdir("\(directory)") == 0
                try #require(isThere)
            }
        }

        package func repository(_ folder: File.Path, tags: [Swift.String] = [], origin: Swift.String = "") async throws -> Swift.String {
            let script = """
                set -e; cd "$1"; shift
                export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
                git init -q -b main . >&2; git add -A -f . >&2; git commit -q --allow-empty -m 1 >&2
                if [ -n "$1" ]; then git remote add origin "$1"; fi; shift
                for tag; do git tag "$tag"; done
                git rev-parse HEAD
                """
            try Fleet.Application.Compose.make("\(root)/\(folder)")
            let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", script, "sh", "\(root)/\(folder)", origin] + tags)
            guard made.code == 0 else { throw Fleet.Error.process(made.err) }
            return made.out.filter { !$0.isWhitespace }
        }
    }
#endif
