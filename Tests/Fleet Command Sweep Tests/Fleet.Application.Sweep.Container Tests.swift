#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Container {
        @Suite struct Test {
            @Test
            func `the run inside keeps the arguments less the program and the container's options`() {
                let given = ["tool/rule", "codes", "sweep", "part", "p1", "--container", "swift:6.4", "--seccomp=s.json", "--work", "work"]
                #expect(Fleet.Application.Sweep.Container.inside(given, image: "swift@sha256:1") == ["codes", "sweep", "part", "p1", "--work", "work", "--image", "swift@sha256:1"])
                #expect(Fleet.Application.Sweep.Container.inside(given + ["--image", "mine"], image: "swift@sha256:1").suffix(2) == ["--image", "mine"])
                #expect(Fleet.Application.Sweep.Container.inside(given, image: nil).last == "work")
                #expect(Fleet.Application.Sweep.Container.inside([], image: nil).isEmpty)
            }

            @Test
            func `a database's variables go into the container, which then has the host's network`() {
                let database = Fleet.Application.Sweep.Container(image: "swift:6.4", environment: ["POSTGRES_HOST", "POSTGRES_DB"])
                let command = database.docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                #expect(command[3..<9] == ["--network", "host", "-e", "POSTGRES_HOST", "-e", "POSTGRES_DB"])
                let none = Fleet.Application.Sweep.Container(image: "swift:6.4").docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                #expect(!none.contains("--network"))
            }

            @Test
            func `the container gets the database's variables and GITHUB_ACTIONS, each only when the sweep has it`() {
                let hosted = Fleet.Application.Sweep.Container.passed { ["POSTGRES_HOST", "GITHUB_ACTIONS", "HOME"].contains($0) }
                #expect(hosted == ["POSTGRES_HOST", "GITHUB_ACTIONS"])
                #expect(Fleet.Application.Sweep.Container.passed { _ in false }.isEmpty)
                let container = Fleet.Application.Sweep.Container(image: "swift:6.4", environment: ["GITHUB_ACTIONS"])
                let command = container.docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                #expect(command[3..<5] == ["-e", "GITHUB_ACTIONS"])
                #expect(!command.contains("--network"))
            }

            @Test
            func `every container says it is CI, so the rule inside does not follow main`() {
                for container in [Fleet.Application.Sweep.Container(image: "i"), Fleet.Application.Sweep.Reports(container: "i").contained(environment: [])] {
                    let command = container.docker(folder: "/w", program: "/t/rule", owner: "0:0", arguments: [])
                    #expect(command.firstIndex(of: "CI=true").map { command[$0 - 1] } == "-e")
                }
            }

            @Test
            func `the reports' container has the seccomp profile the command was given`() {
                let reports = Fleet.Application.Sweep.Reports(container: "swift:6.4", seccomp: "s.json")
                let command = reports.contained(environment: []).docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                #expect(command[3..<5] == ["--security-opt", "seccomp=s.json"])
                #expect(Fleet.Application.Sweep.Container.inside(["rule", "--seccomp", "s.json", "reports"], image: nil) == ["reports"])
            }

            @Test
            func `the reports' container installs the client programs of the server's version from PostgreSQL's repository`() {
                let command = Fleet.Application.Sweep.Reports(container: "swift:6.4").contained(environment: []).docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                let script = command[command.count - 2]
                #expect(
                    script.contains(
                        """
                        apt-get install -y -qq postgresql-common > /dev/null
                        /usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y > /dev/null
                        apt-get install -y -qq postgresql-client-18 > /dev/null
                        """
                    )
                )
                let other = Fleet.Application.Sweep.Container(image: "swift:6.4").docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                #expect(!other[other.count - 2].contains("postgresql"))
            }

            @Test
            func `a part's container leaves the machine a sixth of its memory, so that a build that needs more is killed and not the machine`() throws {
                let room = try #require(Fleet.Application.Sweep.Container.Room(meminfo: "MemTotal:       16000002 kB\nMemFree: 1 kB\nSwapTotal:      18000000 kB\n"))
                #expect(room == .init(memory: 13_333_335, total: 31_333_335))
                let command = Fleet.Application.Sweep.Container(image: "swift:6.4", room: room).docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                #expect(command[3..<7] == ["--memory", "13333335k", "--memory-swap", "31333335k"])
                #expect(Fleet.Application.Sweep.Container.Room(meminfo: "MemTotal: 6 kB")?.total == 5)
                #expect(Fleet.Application.Sweep.Container.Room(meminfo: "") == nil)
            }

            @Test
            func `the container mounts the folder and the program at their own paths and gives the files back`() {
                let container = Fleet.Application.Sweep.Container(image: "swift:6.4", seccomp: ".github/docker/seccomp.json")
                let command = container.docker(folder: "/w", program: "/t/rule", owner: "1001:118", arguments: ["codes", "sweep"])
                #expect(command.prefix(5) == ["docker", "run", "--rm", "--security-opt", "seccomp=.github/docker/seccomp.json"])
                #expect(command.contains("/w:/w"))
                #expect(command.contains("/t/rule:/t/rule:ro"))
                #expect(command.suffix(3) == ["/t/rule", "codes", "sweep"])
                let script = command[command.count - 4]
                #expect(script.contains("install -y -qq libsqlite3-dev curl > /dev/null"))
                #expect(script.contains("chown -R 1001:118 '/w'"))
                #expect(script.hasSuffix("exit $status"))
                let inside = container.docker(folder: "/w", program: "/w/tool/rule", owner: "0:0", arguments: [])
                #expect(!inside.contains("/w/tool/rule:/w/tool/rule:ro"))
            }

            #if !os(Windows)
                @Test(.hang)
                func `a program runs in the container on the machine's files, whose mounted folders are made first`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("docker", "case \"$*\" in *inspect*) echo 'swift@sha256:1';; run*) exit 3;; esac")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, in: "\(root)")
                            let container = Fleet.Application.Sweep.Container(image: "swift:6.4", mounts: ["cache:/cache"])
                            #expect(try await container.pull() == "swift@sha256:1")
                            #expect(try await container.run("/t/rule", ["codes"]) == 3)
                            #expect(try Fleet.Application.Sweep.Graph.entries(of: ".").contains("cache"))
                        }
                    }
                    let calls = try stage.text("calls")
                    #expect(calls.hasPrefix("docker pull -q swift:6.4\ndocker image inspect --format {{index .RepoDigests 0}} swift:6.4\ndocker run --rm -v \(stage.root):\(stage.root) "))
                    #expect(calls.contains(" -v \(stage.root)/cache:/cache "))
                }

                #if os(Linux)
                    @Test(.hang, arguments: [(true, true, " --image swift@sha256:1"), (false, true, " --image swift:6.4"), (true, false, "")])
                    func `the command runs again inside, which is told the image's digest, or else its name`(isRead: Swift.Bool, isNamed: Swift.Bool, image: Swift.String) async throws {
                        let stage = try Fleet.Application.Stage()
                        try stage.tool("docker", "case \"$*\" in *inspect*) echo 'swift@sha256:1'; exit \(isRead ? 0 : 1);; esac")
                        await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, isNamed = isNamed as Swift.Bool] in
                            try await Fleet.Instance.$current.withValue(.tested) {
                                try Fleet.Application.Stage.enter(root, in: "\(root)")
                                #expect(try await Fleet.Application.Sweep.Container(image: "swift:6.4", naming: isNamed).run(["rule", "codes"]) == 0)
                            }
                        }
                        let program = try Fleet.Application.Conformances.absolute("/proc/self/exe")
                        #expect(try stage.text("calls").hasSuffix(" \(program) codes\(image)\n"))
                    }
                #endif

                @Test
                func `an option without its value ends the arguments, and a mounted folder may stand anywhere`() {
                    #expect(Fleet.Application.Sweep.Container.inside(["rule", "codes", "--container"], image: nil) == ["codes"])
                    #expect(Fleet.Application.Sweep.Container.inside(["rule", "--image=mine"], image: "other") == ["--image=mine"])
                    let mounted = Fleet.Application.Sweep.Container(image: "i", mounts: ["/a:/b", "c:/d"]).docker(folder: "/w", program: "/w/rule", owner: "0:0", arguments: [])
                    #expect(mounted[3..<11] == ["-v", "/w:/w", "-w", "/w", "-v", "/a:/b", "-v", "/w/c:/d"])
                }

                @Test
                func `a machine whose memory is not stated, or is more than can be counted, sets no limit`() {
                    #expect(Fleet.Application.Sweep.Container.Room(meminfo: "MemTotal: 0 kB") == nil)
                    #expect(Fleet.Application.Sweep.Container.Room(meminfo: "MemTotal: \(Swift.Int.max) kB\nSwapTotal: \(Swift.Int.max) kB") == nil)
                }
            #endif
        }
    }
#endif
