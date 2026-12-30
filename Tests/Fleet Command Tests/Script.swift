#if Command && !os(Windows)
    import Fleet
    import Process

    enum Script {
        static func install(_ text: Swift.String, at path: Swift.String) throws {
            let written = "mkdir -p \"${1%/*}\" && printf %s \"$2\" > \"$1\" && chmod +x \"$1\""
            let output = try Process.Spawn.run(.init(executable: "/bin/sh", arguments: ["-c", written, "sh", path, text], stdout: .pipe, stderr: .pipe))
            guard output.status == .exited(code: 0) else { throw Fleet.Error.process(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self)) }
        }
    }
#endif
