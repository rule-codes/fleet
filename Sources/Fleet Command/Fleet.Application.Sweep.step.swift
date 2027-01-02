#if Command
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Fleet

    extension Fleet.Application.Sweep {
        static func step(
            _ program: [Swift.String],
            in directory: Swift.String? = nil,
            until end: Swift.ContinuousClock.Instant,
            now: () -> Swift.ContinuousClock.Instant = { .now }
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool) {
            let left = (end - now()).whole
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
                    return try Fleet.Application.spawn(
                        .init(executable: executable, arguments: arguments, environment: environment, stdout: .pipe, stderr: .pipe, directory: path, timeout: timeout)
                    )
                } catch {
                    throw .process("cannot run \(program.prefix(5).joined(separator: " ")): \(error)")
                }
            }
            let (code, late) = Self.ended(output.status, left: end - now())
            return (
                code,
                Self.text(output.stdout),
                Self.text(output.stderr),
                late
            )
        }

        static func ended(_ status: Process.Status, left: Swift.Duration) -> (code: Swift.Int, late: Swift.Bool) {
            let code: Swift.Int
            switch status {
            case .exited(let value): code = Swift.Int(value)
            case .signaled(let signal), .stopped(let signal): code = 128 + Swift.Int(signal)
            }
            return (code, (code == 124 || code == 137) && left <= .seconds(2))
        }

        static func text(_ piped: [Swift.UInt8]?) -> Swift.String { Swift.String(decoding: piped ?? [], as: Swift.UTF8.self) }

        static let stepWatchdog = limited(ending: "exit 124")

        static func limited(ending: Swift.String) -> Swift.String {
            """
            t=$1; shift
            if command -v setsid > /dev/null; then setsid "$@" & else set -m; "$@" & set +m; fi
            p=$!
            \(Fleet.Application.Compose.below)
            stop() {
              for look in 1 2; do kill -STOP -"$p" $(below) 2>/dev/null; done
              kill -KILL -"$p" $(below) 2>/dev/null
            }
            trap 'stop; exit 143' TERM INT HUP
            began=$(date +%s)
            n=0
            tenths=0
            {
              while kill -0 "$p"; do
                if [ "$n" -ge "$t" ]; then stop; \(ending); fi
                if [ "$tenths" -lt 10 ]; then
                  sleep 0.1; tenths=$((tenths + 1)); n=$((tenths / 10))
                else
                  sleep 1; n=$((n + 1)); past=$(($(date +%s) - began))
                  [ "$past" -le "$n" ] || n=$past
                fi
              done
              wait "$p"
            } 2>/dev/null
            """
        }
    }
#endif
