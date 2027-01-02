#if Command
    import Test_Apple_Stream
    import Environment
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Limits

    extension Fleet.Application.Test {
        enum Run {}
    }

    extension Fleet.Application.Test.Run {
        static func tests(
            _ arguments: [Swift.String],
            in directory: Swift.String,
            limit: Swift.Duration = Fleet::Fleet.Limits.tests
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Limits.Run {
            let temporary = ["TMPDIR", "TEMP"].lazy.compactMap { Environment.read($0) }.first { !$0.isEmpty } ?? "/tmp"
            var generator = Swift.SystemRandomNumberGenerator()
            let folder = "\(temporary)/rule-test-\(generator.next())"
            defer { Fleet.Application.Sweep.remove(folder) }
            try Fleet.Application.Compose.make("\(folder)/events")
            let given = "\(folder)/events/\(Self.asked)"
            let words = arguments + Fleet.Application.Test.events(at: given)
            let status = try await Self.status(words, in: directory, folder: folder, limit: limit)
            let root = "\(try Fleet.Application.Rename.resolved(directory))"
            var programs = try Self.files(in: folder, temporary: temporary).map { place, file throws(Fleet::Fleet.Error) in
                Fleet::Fleet.Limits.Program(
                    name: Fleet::Fleet.Limits.Program.name(ofEvents: file) ?? file,
                    stream: .init(try Fleet.Application.Test.Limits.records("\(place)/\(file)"), root: root)
                )
            }
            let whole = Fleet::Fleet.Limits.Program(name: "of the package", stream: .init(try Fleet.Application.Test.Limits.records(given), root: root))
            if !programs.contains(where: \.stream.isUnended) { programs.append(whole) }
            let code: Swift.Int32 =
                switch status {
                case .exited(let value): value
                case .signaled(let signal), .stopped(let signal): Swift.Int32(truncatingIfNeeded: 128 + Swift.Int(signal))
                }
            #if os(Windows)
                let isLate = status == .signaled(signal: 9)
            #else
                let isLate = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(folder)/late"))
            #endif
            return .init(
                code: isLate ? Self.late : code,
                limit: limit,
                isLate: isLate,
                programs: programs,
                log: try Self.log(in: folder),
                killed: Fleet.Application.Fork.Surface.text("\(folder)/killed").flatMap { Swift.Int($0.filter(\.isNumber)) } ?? 0
            )
        }

        static let late: Swift.Int32 = 124

        static func log(
            in folder: Swift.String,
            windows: Swift.Bool = Fleet.Application.Test.isWindows
        ) throws(Fleet::Fleet.Error) -> Swift.String {
            guard !windows else { return "" }
            return try Fleet::Fleet.Composition.text(at: Fleet.Application.Compose.path("\(folder)/log"))
        }

        private static let asked = "events.jsonl"

        private static func files(in folder: Swift.String, temporary: Swift.String) throws(Fleet::Fleet.Error) -> [(place: Swift.String, file: Swift.String)] {
            var folders = ["\(folder)/events"]
            #if os(Windows)
                folders += try Fleet.Application.Sweep.Graph.entries(of: temporary).filter { $0.hasPrefix("swiftpm-test-output-") }.map { "\(temporary)/\($0)" }
            #endif
            var files: [(place: Swift.String, file: Swift.String)] = []
            for folder in folders {
                files += try Fleet.Application.Sweep.Graph.entries(of: folder).filter { $0.hasPrefix("event-stream-") }.sorted().map { (place: folder, file: $0) }
            }
            return files
        }

        private static func status(
            _ arguments: [Swift.String],
            in directory: Swift.String,
            folder: Swift.String,
            limit: Swift.Duration
        ) async throws(Fleet::Fleet.Error) -> Process.Status {
            let path = try Fleet.Application.Compose.path(directory)
            #if os(Windows)
                let (executable, words) = Fleet.Application.Test.program(arguments)
                let timeout: Swift.Duration? = limit
            #else
                let executable = "/bin/bash"
                let words = ["-c", Self.script, folder, "\(limit.whole)", "swift"] + arguments
                let timeout: Swift.Duration? = nil
            #endif
            return try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                try Fleet.Application.again { () throws(Fleet::Fleet.Error) -> Process.Status in
                    do throws(Process.Error) {
                        return try Process.Spawn.run(.init(executable: executable, arguments: words, directory: path, timeout: timeout)).status
                    } catch {
                        throw .process("cannot run swift test: \(error)")
                    }
                } ended: { status throws(Fleet::Fleet.Error) in
                    (status, try Self.log(in: folder))
                }
            }
        }

        static let script = """
            folder=$0; limit=$1; shift
            : > "$folder/log"
            killed() { awk '$1 == "oom_kill" { print $2 }' /proc/vmstat 2> /dev/null || echo 0; }
            before=$(killed)
            mkfifo "$folder/out"
            tee "$folder/log" < "$folder/out" >&2 &
            shown=$!
            if command -v stdbuf > /dev/null; then set -- stdbuf -oL "$@"; fi
            if command -v setsid > /dev/null; then setsid "$@" > "$folder/out" 2>&1 & else set -m; "$@" > "$folder/out" 2>&1 & set +m; fi
            p=$!
            \(Fleet.Application.Compose.below)
            stop() { d=$(below); kill -KILL -"$p" $d 2> /dev/null; }
            find() {
              for q in $(below); do
                if [ -r "/proc/$q/cmdline" ]; then tr '\\0' '\\n' < "/proc/$q/cmdline"; else ps -o command= -p "$q"; fi
              done 2> /dev/null | grep -o '/[^ ]*/swiftpm-test-output-[^/]*' | head -n 1
            }
            keep() {
              for f in "$from"/event-stream-*.jsonl; do
                e="$folder/events/${f##*/}"
                [ -e "$e" ] || ln "$f" "$e" 2> /dev/null
              done
            }
            watch() {
              from=
              while kill -0 "$p" 2> /dev/null; do
                if [ -n "$from" ]; then keep; sleep 0.2; else sleep 0.3; from=$(find); fi
                [ "$SECONDS" -lt "$limit" ] && continue
                : > "$folder/late"
                [ -z "$from" ] || for f in "$from"/event-stream-*.jsonl; do cp "$f" "$folder/events/" 2> /dev/null; done
                stop
                return
              done
            }
            watch &
            watcher=$!
            trap 'stop; kill "$watcher"; exit 143' TERM INT HUP
            wait "$p"
            code=$?
            kill "$watcher" 2> /dev/null
            n=0; while kill -0 "$shown" 2> /dev/null && [ "$n" -lt 20 ]; do sleep 0.1; n=$((n + 1)); done
            echo "$(($(killed) - before))" > "$folder/killed"
            exit "$code"
            """
    }
#endif
