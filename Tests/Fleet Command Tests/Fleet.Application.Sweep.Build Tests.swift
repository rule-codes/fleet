#if Command
    import Command
    import File_System
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Build {
        @Suite struct Test {
            @Test
            func `the build copies the product and gives it to the owner only when one is named`() {
                let build = Fleet.Application.Sweep.Build(product: "census", configuration: "debug")
                let plain = build.script(package: "/s/census-server", scratch: "/s/census-server/.build", into: "/o/census", owner: nil)
                #expect(plain.contains("swift build --package-path '/s/census-server' --scratch-path '/s/census-server/.build' -c debug --enable-all-traits"))
                #expect(plain.contains("--product 'census'"))
                #expect(plain.hasSuffix("/census\" '/o/census'"))
                let owned = build.script(package: "/s/census-server", scratch: "/tmp/build", into: "/o/census", owner: "1001:118")
                #expect(owned.hasSuffix("chown -R 1001:118 '/o/census' '/s/census-server'"))
            }

            @Test(.timeLimit(.minutes(5)))
            func `the destination makes the folder and leaves the file to the copy`() throws {
                let root = "/tmp/rule-sweep-build-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(root) }
                let (folder, file) = try Fleet.Application.Sweep.Build.destination("\(root)/out/rule")
                #expect(folder.hasSuffix("/out"))
                #expect(file == "\(folder)/rule")
                #expect(File(try Fleet.Application.Compose.path(folder)).stat.isDirectory)
                #expect(!File(try Fleet.Application.Compose.path(file)).stat.isDirectory)
            }

            @Test
            func `the image, the version of Xcode and the folder of the checkout are read`() throws {
                let command = try Command.parse(Fleet.Application.Sweep.Build.self, from: ["--image", "i", "--xcode", "27", "--source", "s"], initial: .init())
                #expect([command.image, command.xcode, command.source] == ["i", "27", "s"])
            }

            @Test
            func `a file named alone stands in the current folder, and one at the root has no second slash`() throws {
                #expect(try Fleet.Application.Sweep.Build.destination("/rule") == ("/", "/rule"))
                let (folder, file) = try Fleet.Application.Sweep.Build.destination("rule")
                #expect(file == "\(folder)/rule")
                #expect(folder == "\(try Fleet.Application.Rename.resolved("."))")
            }

            @Test
            func `the first word of an answer is taken, and an empty answer has none`() {
                #expect(Fleet.Application.Sweep.Build.word("1001 1002\n") == "1001")
                #expect(Fleet.Application.Sweep.Build.word("\n").isEmpty)
            }

            #if !os(Windows)
                static func stage() async throws -> (stage: Fleet.Application.Stage, commit: Swift.String) {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("here\n", to: "origin/o/tool/server/file")
                    try stage.write("built\n", to: "made/serve")
                    try stage.tool("swift", "case \"$*\" in *--show-bin-path*) echo '\(stage.root)/made';; esac")
                    return (stage, try await stage.repository("origin/o/tool"))
                }

                static func run(_ stage: Fleet.Application.Stage, _ options: [Swift.String], exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(["sweep", "build", "--repository", "o/tool", "--product", "serve"] + options, exit: code, environment: stage.redirected)
                }

                @Test(.timeLimit(.minutes(5)))
                func `the product of a commit is built and copied, and its checkout is removed`() async throws {
                    let (stage, commit) = try await Self.stage()
                    let ended = try await Self.run(stage, ["--commit", commit, "--path", "server", "--into", "out/serve"])
                    #expect(ended.out == "serve of o/tool at \(commit) is at out/serve\n")
                    #expect(try stage.text("out/serve") == "built\n")
                    #expect(try !stage.exists("work-build"))
                    let checkout = "\(stage.root)/work-build/tool"
                    #expect(try stage.calls.first == "swift --version")
                    #expect(try stage.calls.dropFirst().allSatisfy { $0.contains("--package-path \(checkout)/server --scratch-path \(checkout)/server/.build -c release") })
                    let root = try await Self.run(stage, ["--commit", commit, "--into", "out/root", "--configuration", "debug"])
                    #expect(root.out.hasSuffix(" is at out/root\n"))
                    #expect(try stage.calls.last?.contains("--package-path \(checkout) --scratch-path \(checkout)/.build -c debug") == true)
                }

                @Test(.timeLimit(.minutes(5)))
                func `a build that fails, is ended by a signal or has no place for its file ends with the status 1`() async throws {
                    let (stage, commit) = try await Self.stage()
                    try stage.write("", to: "file")
                    let misplaced = try await Self.run(stage, ["--commit", commit, "--into", "file/serve"], exit: 1)
                    #expect(misplaced.err.contains("rule codes sweep build: "))
                    #expect(misplaced.out == "::error::serve of o/tool at \(commit) did not build\n")
                    for body in ["exit 3", "kill -9 $PPID"] {
                        try stage.tool("swift", body)
                        #expect(try await Self.run(stage, ["--commit", commit], exit: 1).out == "::error::serve of o/tool at \(commit) did not build\n")
                        #expect(try !stage.exists("work-build"))
                    }
                }

                @Test(.timeLimit(.minutes(5)))
                func `a build without a repository, a commit or a known configuration is refused, and so is a commit that is none`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let refused = "rule codes sweep build: --repository owner/name, --commit and --configuration debug or release are needed\n"
                    for options in [["--repository", "tool", "--commit", "1"], [], ["--commit", "1", "--configuration", "fast"]] {
                        #expect(try await stage.run(["sweep", "build"] + options, exit: 2).err == refused)
                    }
                    let unknown = try await stage.run("sweep", "build", "--commit", "1", exit: 2)
                    #expect(unknown.err.hasPrefix("rule codes sweep build: rule-codes/rule at 1 could not be fetched: "))
                }

                #if os(Linux)
                    @Test(.timeLimit(.minutes(5)))
                    func `with an image the build runs in it, with the checkout and the file's folder, and gives the file to the user`() async throws {
                        let (stage, commit) = try await Self.stage()
                        try stage.tool("docker", "")
                        try stage.tool("id", "[ $1 = -u ] && echo 7 || echo 8")
                        _ = try await Self.run(stage, ["--commit", commit, "--into", "out/serve", "--image", "swift:x"])
                        let calls = try stage.text("calls")
                        let checkout = "\(stage.root)/work-build/tool"
                        #expect(calls.contains("docker run --rm -v \(checkout):\(checkout) -v \(stage.root)/out:\(stage.root)/out swift:x bash -ec apt-get update -qq && "))
                        #expect(calls.contains(" --scratch-path '/tmp/build' "))
                        #expect(calls.contains("chown -R 7:8 '\(stage.root)/out/serve' '\(checkout)'"))
                    }
                #endif

                @Test(.timeLimit(.minutes(5)))
                func `a program that cannot be started is named by its first three words`() async {
                    let long = Swift.String(repeating: "x", count: 4_000_000)
                    await #expect {
                        try await Fleet.Application.Sweep.Build.spawn(["bash", "-ec", "true", long])
                    } throws: {
                        "\($0)".contains("cannot run bash -ec true: ")
                    }
                }
            #endif
        }
    }
#endif
