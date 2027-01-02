#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Process
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    #if !os(Windows)
        @Suite(.instance, .bug("https://github.com/rule-codes/Issues/issues/442")) struct `Fleet.Application.Sweep.step Tests` {
            static func step(
                _ script: Swift.String,
                in folder: Swift.String? = nil,
                left: Swift.Duration
            ) async throws(Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, late: Swift.Bool) {
                let now = Swift.ContinuousClock.now
                return try await Fleet.Application.Sweep.step(["sh", "-c", script], in: folder, until: now + left, now: { now })
            }

            @Test(.hang)
            func `a step gives its exit status and both its outputs, and runs in the folder it is given`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try await Self.step("pwd; echo b >&2; exit 3", in: stage.root, left: .seconds(600)) == (3, "\(stage.root)\n", "b\n", false))
            }

            @Test(.hang)
            func `a step counts its time from now, and an output that was not piped is no text`() async throws {
                #expect(try await Fleet.Application.Sweep.step(["echo", "a"], until: .now + .seconds(600)) == (0, "a\n", "", false))
                #expect(Fleet.Application.Sweep.text(nil).isEmpty)
            }

            @Test(.hang)
            func `a step with less than a second left does not start and is late`() async throws {
                #expect(try await Self.step("exit 0", in: "/no/such/folder", left: .milliseconds(999)) == (124, "", "", true))
            }

            @Test(.hang)
            func `a step that outlives its time is stopped with every process it started, and is late`() async throws {
                #expect(try await Self.step("sleep 600 & sleep 600; echo ended", left: .seconds(1)) == (124, "", "", true))
            }

            static let nested = """
                echo $$ >> "$1"
                [ "$2" = 0 ] && exec sleep 600
                if command -v setsid > /dev/null; then setsid sh "$0" "$1" $(($2 - 1)) & else set -m; sh "$0" "$1" $(($2 - 1)) & set +m; fi
                wait
                """

            static func nesting(in stage: Fleet.Application.Stage) throws -> [Swift.String] {
                try stage.write(nested, to: "nested.sh")
                return ["sh", "\(stage.root)/nested.sh", "\(stage.root)/started", "2"]
            }

            static func left(_ stage: Fleet.Application.Stage) async throws -> [Swift.String] {
                let started = try stage.text("started").split(separator: "\n").map(Swift.String.init)
                #expect(started.count == 3)
                let seen = try await Fleet.Application.Sweep.Lint.run(["ps", "-o", "stat,command", "-p", started.joined(separator: ",")])
                return seen.out.split(separator: "\n").dropFirst().map(Swift.String.init).filter { !$0.hasPrefix("Z") }
            }

            @Test(.hang)
            func `a step stopped at its time leaves no program of another process group running`() async throws {
                let stage = try Fleet.Application.Stage()
                let ended = try await Fleet.Application.Sweep.step(try Self.nesting(in: stage), until: .now + .seconds(2))
                #expect(ended == (124, "", "", true))
                #expect(try await Self.left(stage) == [])
            }

            @Test(.hang)
            func `a run with a time limit and no limit of silence leaves no program of another process group running`() async throws {
                let stage = try Fleet.Application.Stage()
                let ended = try await Fleet.Application.Compose().run(
                    try Self.nesting(in: stage),
                    shown: "a step",
                    in: File.Directory(try Fleet.Application.Compose.path(stage.root)),
                    log: "\(stage.root)/log",
                    timeout: .seconds(2)
                )
                #expect(ended == (.signaled(signal: 9), ""))
                #expect(try await Self.left(stage) == [])
            }

            @Test(.hang)
            func `a run with a time limit keeps the output and the status of its program`() async throws {
                let stage = try Fleet.Application.Stage()
                let ended = try await Fleet.Application.Compose().run(
                    ["sh", "-c", "echo a; echo b >&2; exit 3"],
                    shown: "a step",
                    in: File.Directory(try Fleet.Application.Compose.path(stage.root)),
                    log: "\(stage.root)/log",
                    timeout: .seconds(600)
                )
                #expect(ended == (.exited(code: 3), "a\nb\n"))
            }

            @Test
            func `the status of a stopped program is late only in the last two seconds, and another status never`() {
                typealias Sweep = Fleet.Application.Sweep
                for code in [124, 137] as [Swift.Int32] {
                    #expect(Sweep.ended(.exited(code: code), left: .seconds(2)) == (Swift.Int(code), true))
                    #expect(Sweep.ended(.exited(code: code), left: .milliseconds(2_001)) == (Swift.Int(code), false))
                }
                #expect(Sweep.ended(.exited(code: 1), left: .zero) == (1, false))
                #expect(Sweep.ended(.stopped(signal: 19), left: .zero) == (147, false))
            }

            @Test(.hang)
            func `a step ended by a signal gives the status a shell gives it`() async throws {
                #expect(try await Self.step("kill -KILL $PPID", left: .seconds(600)) == (137, "", "", false))
            }

            @Test(.hang)
            func `a step that cannot start is an error that names it`() async throws {
                let error = await #expect(throws: Fleet.Error.self) { try await Self.step("exit 0", in: "/no/such/folder", left: .seconds(600)) }
                #expect(error.map { "\($0)".contains("cannot run sh -c exit 0: ") } == true)
            }
        }
    #endif
#endif
