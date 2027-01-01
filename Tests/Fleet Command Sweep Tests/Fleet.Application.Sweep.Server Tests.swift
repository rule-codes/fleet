#if Command
    import Fleet_Command_Test_Support
    import Command
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Server {
        @Suite struct Test {
            static let errors = [
                ".build/checkouts/iso-9945/Sources/A.swift:3:1: error: x", "Packages/json/Sources/B.swift:1:1: error: y", "Sources/C.swift:2:2: error: z",
            ]

            @Test
            func `each option is taken under its name`() throws {
                let options = ["--keep", "k", "--work", "w", "--at", "a@b", "--sdk", "s"]
                let command = try Command.parse(Fleet.Application.Sweep.Server.self, from: options, initial: .init())
                #expect([command.keep, command.work, command.at, command.sdk] == ["k", "w", "a@b", "s"])
            }

            @Test
            func `an error names the package whose folder holds its file, and the server for its own files`() {
                #expect(Fleet.Application.Sweep.Server.failed(Self.errors, product: "host") == ["host", "iso-9945", "json"])
                #expect(Fleet.Application.Sweep.Server.failed([], product: "host").isEmpty)
            }

            @Test
            func `the summary names what failed and the heads that were built`() {
                let server = Fleet.Application.Sweep.Server(product: "host", sdk: "static", triple: "musl")
                let red = server.summary(isGreen: false, server: "abc", errors: Self.errors, heads: [("json", "123")])
                #expect(red.contains("Red. Packages that fail:\n- host\n- iso-9945\n- json\n"))
                #expect(red.contains("| json | 123 |\n</details>\n"))
                #expect(server.summary(isGreen: false, server: "abc", errors: [], heads: []).contains("- none named in an error; see the log"))
                #expect(server.summary(isGreen: true, server: "abc", errors: [], heads: []).contains("\nGreen.\n"))
            }

            #if os(Linux)
                static let swift = """
                    case "$*" in
                      --version) echo 'Swift version 6.4.4';;
                      "package compute-checksum"*) cat "$TMPDIR/checksum" 2> /dev/null || echo cacacacacacacacacacacacacacacacacacacacacacacacacacacacacacacaca;;
                      "sdk install"*) for last; do :; done; mkdir -p "$last/static.artifactbundle";;
                      "package resolve"*) mkdir -p .build/checkouts/json; echo resolved;;
                      "package edit"*) mkdir -p Packages/path;;
                      build*) if [ -e "$TMPDIR/broken" ]; then echo "$PWD/.build/checkouts/json/Sources/A.swift:3:1: error: no such type"; exit 1; fi;;
                    esac
                    """

                static let options = [
                    "--product", "host", "--sdk", "static", "--bundle", "https://b", "--checksum", "cacacacacacacacacacacacacacacacacacacacacacacacacacacacacacacaca", "--triple", "musl",
                ]

                static func stage() async throws -> (stage: Fleet.Application.Stage, head: Swift.String) {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("swift", Self.swift)
                    try stage.tool("curl", "exit 0")
                    try stage.write("pins", to: "origin/o/host/Package.resolved")
                    let head = try await stage.repository("origin/o/host")
                    return (stage, Swift.String(head.prefix(7)))
                }

                static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32) async throws -> Fleet.Application.Stage.Ended {
                    let variables = stage.redirected.merging(["GIT_CONFIG_GLOBAL": "\(stage.root)/gitconfig"]) { $1 }
                    return try await stage.run(["sweep", "server", "--repository"] + options + Self.options, exit: code, environment: variables)
                }

                @Test(.hang)
                func `the server is built without its pins, with the packages at the commits that are named`() async throws {
                    let (stage, head) = try await Self.stage()
                    try stage.write("stale", to: "work/server/stale")
                    let ended = try await Self.run(stage, "o/host", "--at", "path@abc json@def", exit: 0)
                    #expect(ended.out.contains("$ swift --version\nSwift version 6.4.4\n"))
                    #expect(ended.out.contains("$ swift build -c release "))
                    let row = "| json | \(head) |\n| path | \(head) |\n</details>\n"
                    let green = try stage.text("work/summary.md")
                    #expect(green.hasPrefix("## host of o/host for musl (static)\n\no/host at \(head).\n\nGreen.\n"))
                    #expect(green.hasSuffix(row))
                    #expect(try !stage.exists("work/server/Package.resolved"))
                    #expect(try stage.text("gitconfig").contains(" codes sweep credential"))
                    #expect(try stage.text("gitconfig").contains("useHttpPath = true"))
                    let (sdks, cache) = ("\(stage.root)/keep/sdks", "\(stage.root)/keep/swiftpm")
                    #expect(
                        try stage.calls == [
                            "swift --version", "curl -sSfL --retry 5 --retry-all-errors --create-dirs -o \(stage.root)/work/sdk.tar.gz https://b",
                            "swift package compute-checksum \(stage.root)/work/sdk.tar.gz",
                            "swift sdk install \(stage.root)/work/sdk.tar.gz --swift-sdks-path \(sdks)", "swift package resolve --cache-path \(cache)",
                            "swift package edit path --revision abc", "swift package edit json --revision def",
                            "swift build -c release --swift-sdk musl --swift-sdks-path \(sdks) --cache-path \(cache) --product host",
                        ]
                    )
                }

                @Test(.hang)
                func `a build that fails names the packages of its errors, and an SDK that is kept is not installed again`() async throws {
                    let (stage, head) = try await Self.stage()
                    try stage.write("", to: "broken")
                    try stage.write("", to: "keep/sdks/static.artifactbundle/info.json")
                    let ended = try await Self.run(stage, "o/host", exit: 1)
                    #expect(ended.out.hasSuffix("\n::error title=musl::json does not build for musl\n"))
                    let red = try stage.text("work/summary.md")
                    #expect(red.contains("\nRed. Packages that fail:\n- json\n\n```\n.build/checkouts/json/Sources/A.swift:3:1: error: no such type\n```\n"))
                    #expect(red.hasSuffix("| json | \(head) |\n</details>\n"))
                    #expect(try !stage.calls.contains { $0.hasPrefix("swift sdk") })
                }

                @Test(.hang)
                func `a web client is built in its folder, with a bundle that is kept under its own name`() async throws {
                    let (stage, _) = try await Self.stage()
                    try stage.write("pins", to: "origin/o/web/host-web/Package.resolved")
                    _ = try await stage.repository("origin/o/web")
                    try stage.write("", to: "keep/sdks/kit.artifactbundle/info.json")
                    let options = ["--folder", "host-web", "--build-system", "native", "--bundle", "https://b/kit.artifactbundle.tar.gz"]
                    let variables = stage.redirected.merging(["GIT_CONFIG_GLOBAL": "\(stage.root)/gitconfig"]) { $1 }
                    let arguments = ["sweep", "server", "--repository", "o/web", "--product", "host-web", "--sdk", "wasm", "--triple", "wasm", "--checksum"]
                    _ = try await stage.run(arguments + [Self.options[7]] + options, exit: 0, environment: variables)
                    #expect(try !stage.calls.contains { $0.hasPrefix("swift sdk") })
                    #expect(try stage.calls.last?.hasSuffix("--build-system native --product host-web") == true)
                    #expect(try !stage.exists("work/server/host-web/Package.resolved"))
                }

                @Test(.hang)
                func `what a build lacks ends with the status 2`() async throws {
                    let (stage, _) = try await Self.stage()
                    #expect(try await Self.run(stage, "o/host", "--at", "json", exit: 2).err == "rule codes sweep server: --at json is not package@commit\n")
                    #expect(try await Self.run(stage, "o/none", exit: 2).err == "rule codes sweep server: git clone --depth ended with 128\n")
                    #expect(
                        try await stage.run("sweep", "server", "--repository", "o/host", exit: 2).err
                            == "rule codes sweep server: --repository, --product, --sdk, --bundle, --checksum and --triple are needed\n"
                    )
                }
            #endif
        }
    }
#endif

#if Command && os(Linux)
    extension Fleet.Application.Sweep.Server.Test {
        @Test(.hang)
        func `an SDK whose checksum is not the named one is not installed`() async throws {
            let (stage, _) = try await Self.stage()
            try stage.write("d\n", to: "checksum")
            let ended = try await Self.run(stage, "o/host", exit: 2)
            #expect(ended.err.hasPrefix("rule codes sweep server: "))
            #expect(try !stage.calls.contains { $0.hasPrefix("swift sdk") })
        }
    }
#endif
