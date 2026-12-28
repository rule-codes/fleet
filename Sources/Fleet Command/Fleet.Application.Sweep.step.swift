#if Command
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Fleet

    extension Fleet.Application.Sweep {
        static func step(
            _ program: [Swift.String],
            in directory: Swift.String? = nil,
            until end: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool) {
            let left = (end - Swift.ContinuousClock.now).components.seconds
            guard left > 0 else { return (124, "", "", true) }
            let path = try directory.map { directory throws(Fleet::Fleet.Error) in try Fleet.Application.Compose.path(directory) }
            #if os(Windows)
                let executable = Package::Package.Manager.launcher
                let arguments = ["/c"] + program
                let timeout: Swift.Duration? = .seconds(left)
            #else
                let executable = "/bin/sh"
                let arguments = ["-c", Self.stepWatchdog, "rule-step", "\(left)", Package::Package.Manager.launcher] + program
                let timeout: Swift.Duration? = nil
            #endif
            let environment = Pinned.environment(naming: nil)
            let output = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) -> Process.Output in
                do throws(Process.Error) {
                    return try Process.Spawn.run(
                        .init(executable: executable, arguments: arguments, environment: environment, stdout: .pipe, stderr: .pipe, directory: path, timeout: timeout)
                    )
                } catch {
                    throw .process("cannot run \(program.prefix(5).joined(separator: " ")): \(error)")
                }
            }
            let code: Swift.Int
            switch output.status {
            case .exited(let value): code = Swift.Int(value)
            case .signaled(let signal), .stopped(let signal): code = 128 + Swift.Int(signal)
            }
            let late = (code == 124 || code == 137) && Swift.ContinuousClock.now + .seconds(2) >= end
            return (
                code,
                Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self),
                Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self),
                late
            )
        }

        static let stepWatchdog = """
            t=$1; shift
            if command -v setsid > /dev/null; then setsid "$@" & else set -m; "$@" & set +m; fi
            p=$!
            trap 'kill -KILL -"$p" 2>/dev/null; exit 143' TERM INT HUP
            n=0
            tenths=0
            while kill -0 "$p" 2>/dev/null; do
              if [ "$n" -ge "$t" ]; then kill -KILL -"$p" 2>/dev/null; exit 124; fi
              if [ "$tenths" -lt 10 ]; then
                sleep 0.1; tenths=$((tenths + 1)); n=$((tenths / 10))
              else
                sleep 1; n=$((n + 1))
              fi
            done
            wait "$p"
            """
    }
#endif
