#if Command && !os(Windows)
    import Environment
    import Process
    import Process_Current
    import Rule
    import Testing

    #if canImport(Glibc)
        import Glibc
    #else
        import Darwin
    #endif

    @testable import Rule_Command

    extension Rule.Application.Stage {
        static func enter(_ root: Swift.String, _ stated: [Swift.String: Swift.String] = [:], in directory: Swift.String? = nil) throws {
            let bin = "\(root)/bin"
            _ = try Process.Spawn.run(.init(executable: "/bin/sh", arguments: ["-c", install], directory: Rule.Application.Compose.path(bin)))
            for name in ["CI", "GITHUB_OUTPUT", "GITHUB_REPOSITORY", "GH_TOKEN"] { try Environment.write.unset(name) }
            try Environment.write("PATH", to: "\(bin):\(Environment.read("PATH") ?? "/usr/bin:/bin")")
            try Environment.write("TMPDIR", to: root)
            for (name, value) in stated { try Environment.write(name, to: value) }
            if let directory {
                let isThere = unsafe chdir(directory) == 0
                try #require(isThere)
            }
        }

        func repository(_ folder: Swift.String, tags: [Swift.String] = [], origin: Swift.String = "") async throws -> Swift.String {
            let script = """
                set -e; cd "$1"; shift
                export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
                git init -q -b main . >&2; git add -A -f . >&2; git commit -q --allow-empty -m 1 >&2
                if [ -n "$1" ]; then git remote add origin "$1"; fi; shift
                for tag; do git tag "$tag"; done
                git rev-parse HEAD
                """
            try Rule.Application.Compose.make("\(root)/\(folder)")
            let made = try await Rule.Application.Sweep.Lint.run(["sh", "-c", script, "sh", "\(root)/\(folder)", origin] + tags)
            guard made.code == 0 else { throw Rule.Error.process(made.err) }
            return made.out.filter { !$0.isWhitespace }
        }
    }
#endif
