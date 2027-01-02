#if Command
    import Fleet_Command_Test_Support
    import Command
    import Process
    import Process_Current
    import Fleet
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Keep {
        @Suite struct Test {
            @Test
            func `each option is taken under its name`() throws {
                let options = ["--directory", "d", "--branch", "b", "--message", "m", "--body", "t", "--name", "n", "--email", "e"]
                let command = try Command.parse(Fleet.Application.Sweep.Keep.self, from: options, initial: .init())
                #expect([command.directory, command.branch, command.message, command.body, command.name, command.email] == ["d", "b", "m", "t", "n", "e"])
            }

            @Test
            func `a commit names its author and subject, and a body only when there is one`() {
                let plain = Fleet.Application.Sweep.Keep(message: "The linux sweep", name: "A", email: "a@example.com")
                #expect(plain.commit() == ["-c", "user.name=A", "-c", "user.email=a@example.com", "commit", "-q", "-m", "The linux sweep"])
                let bodied = Fleet.Application.Sweep.Keep(message: "The linux sweep", body: "run 1", name: "A", email: "a@example.com")
                #expect(bodied.commit().suffix(2) == ["-m", "run 1"])
            }

            #if !os(Windows)
                static func said(_ stage: Fleet.Application.Stage, waiting: [Swift.Int], isCancelled: Swift.Bool = false, exit code: Swift.Int32) async throws -> Swift.String {
                    let result = await #expect(processExitsWith: .exitCode(code), observing: [\.standardOutputContent]) {
                        [root = stage.root as Swift.String, waiting = waiting as [Swift.Int], isCancelled = isCancelled as Swift.Bool] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, in: "\(root)")
                            let clock = Fleet.Application.Stage.Still(isCancelled: isCancelled)
                            let code = try await Fleet.Application.Sweep.Keep(directory: "kept", message: "The sweep", name: "A", email: "a@b").keep(clock: clock)
                            #expect(clock.slept.withLock { $0 } == waiting.map { .seconds($0) })
                            Process.Exit.normal(code)
                        }
                    }
                    return Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
                }

                @Test(.hang)
                func `a change is committed as its author and stands on the branch of origin, and without one nothing is kept`() async throws {
                    let stage = try Fleet.Application.Stage()
                    _ = try await stage.repository("origin")
                    _ = try await stage.repository("work/sweeps", origin: "\(stage.root)/origin")
                    try stage.write("kept", to: "work/sweeps/record")
                    let options = ["--message", "The linux sweep", "--body", "run 1", "--name", "A", "--email", "a@example.com"]
                    #expect(try await stage.run(["sweep", "keep"] + options, environment: stage.redirected).out == "Kept on sweeps: The linux sweep\n")
                    let log = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/origin", "log", "-1", "--format=%an %ae %s %b", "sweeps"])
                    #expect(log.out == "A a@example.com The linux sweep run 1\n\n")
                    #expect(try await stage.run(["sweep", "keep"] + options, environment: stage.redirected).out == "Nothing to keep in work/sweeps.\n")
                }

                @Test(.hang)
                func `a push that another one beat is tried again on top of it, and given up after five tries`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("git", "case \"$*\" in *--cached*) exit 1;; *push*) if [ -e again ]; then exit 0; fi; touch again; exit 1;; esac")
                    #expect(try await Self.said(stage, waiting: [3], exit: 0) == "Kept on sweeps: The sweep\n")
                    #expect(
                        try stage.calls == [
                            "git -C kept add -A", "git -C kept diff --cached --quiet", "git -C kept -c user.name=A -c user.email=a@b commit -q -m The sweep",
                            "git -C kept push -q origin HEAD:sweeps", "git -C kept -c user.name=A -c user.email=a@b pull -q --rebase origin sweeps",
                            "git -C kept push -q origin HEAD:sweeps",
                        ]
                    )
                    try stage.tool("git", "case \"$*\" in *--cached*|*push*) exit 1;; esac")
                    #expect(try await Self.said(stage, waiting: [3, 6, 9, 12, 15], exit: 1) == "The commit could not be pushed to sweeps after 5 tries.\n")
                    #expect(try await Self.said(stage, waiting: [], isCancelled: true, exit: 1) == "The commit could not be pushed to sweeps after 5 tries.\n")
                }

                @Test(.hang)
                func `what cannot be added or committed is named, and a commit needs its message`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("git", "exit 1")
                    #expect(try await stage.run("sweep", "keep", "--message", "m", exit: 1).out == "The changes in work/sweeps could not be added.\n")
                    try stage.tool("git", "case \"$*\" in *--cached*|*commit*) exit 1;; esac")
                    #expect(try await stage.run("sweep", "keep", "--message", "m", "--directory", "d", exit: 1).out == "The changes in d could not be committed.\n")
                    #expect(try await stage.run("sweep", "keep", exit: 2).err == "rule codes sweep keep: --message is needed\n")
                    let result = await #expect(processExitsWith: .exitCode(1), observing: [\.standardErrorContent]) {
                        try await Fleet.Instance.$current.withValue(.tested) {
                            var keep = Fleet.Application.Sweep.Keep(directory: "a\0b", message: "m")
                            try await keep.run()
                        }
                    }
                    #expect(Swift.String(decoding: try #require(result).standardErrorContent, as: Swift.UTF8.self).hasPrefix("rule codes sweep keep: cannot run git -C a"))
                }
            #endif
        }
    }
#endif
