#if Command
    import Process
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Break {
        enum Timed {}
    }

    extension Fleet.Application.Break.Timed {
        static let script = """
            times=$1; shift
            LC_NUMERIC=C TIMEFORMAT='\(Fleet::Fleet.Limits.Cost.format)'
            { time "$@" 2>&3; } 3>&2 2>"$times"
            """

        static let contained = """
            mark="TEST_MUTATION_RUN=$$.$RANDOM.$RANDOM"
            export "$mark"
            "$@"
            code=$?
            started() {
              [ "$1" != "$$" ] || return 1
              local line part
              { IFS= read -r line < "/proc/$1/stat"; } 2>/dev/null || return 1
              set -- "$1" ${line##*) }
              case $2 in Z | X) return 1 ;; esac
              [ "$5" != "$$" ] || return 0
              while IFS= read -r -d "" part; do [ "$part" != "$mark" ] || return 0; done 2>/dev/null < "/proc/$1/environ"
              return 1
            }
            for round in {1..100}; do
              left=
              for entry in /proc/[0-9]*; do
                if started "${entry#/proc/}"; then left=1; kill -KILL "${entry#/proc/}" 2>/dev/null; fi
              done
              [ -n "$left" ] || break
            done
            exit "$code"
            """

        static func run(
            _ program: [Swift.String],
            script: Swift.String = Self.script,
            limits: [Swift.String] = [],
            times: Swift.String,
            contained: Swift.Bool = false
        ) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, output: Swift.String, processor: Fleet.Application.Break.Spent) {
            let ended = try await Fleet.Application.Sweep.Lint.ended(
                (contained ? ["setsid", "--wait", "bash", "-c", Self.contained, "bash"] : []) + ["bash", "-c", script, "bash", times] + limits + program
            )
            let processor = try processor(times: times, of: program.prefix(3).joined(separator: " "), ended: ended)
            let code: Swift.Int
            switch ended.status {
            case .exited(let value): code = Swift.Int(value)
            case .signaled(let signal), .stopped(let signal): code = 128 + Swift.Int(signal)
            }
            return (code, "\(ended.error)\n\(ended.output)", processor)
        }

        static func processor(
            times: Swift.String,
            of program: Swift.String,
            ended: Process.Output
        ) throws(Fleet::Fleet.Error) -> Fleet.Application.Break.Spent {
            let held: Swift.String
            do throws(Fleet::Fleet.Error) {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(times))
                if let processor = Fleet::Fleet.Limits.Cost.processor(text).flatMap(Fleet.Application.Break.Spent.init) { return processor }
                held = "the times file held \(Swift.String(reflecting: Swift.String(text.suffix(400))))"
            } catch {
                held = "\(error)"
            }
            throw .unmeasured(
                "bash gave no processor time for \(program): bash ended with \(ended.exit); \(held); "
                    + "the run wrote \(Swift.String(reflecting: Swift.String(ended.said.suffix(400))))"
            )
        }
    }
#endif
