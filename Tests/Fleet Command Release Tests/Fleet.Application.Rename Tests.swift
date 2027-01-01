#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.hang)
    struct `Fleet.Application.Rename Tests` {
        @Test
        func `an argument that is no directory is refused, not an end of the run`() throws {
            let rename = Fleet.Application.Rename(directories: ["/nonexistent/checkout", #filePath])
            #expect(try rename.outcome() == 1)
        }

        @Test
        func `a name that cannot be a path is an error that names it`() {
            let error = #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Rename.path("a\0b") }
            #expect(error.map { "\($0)".contains("is not a path") } == true)
        }

        #if !os(Windows)
            static let manifest = """
                // swift-tools-version: 6.0
                import PackageDescription
                let package = Package(
                    name: "shop",
                    targets: [.target(name: "Shop", dependencies: [.product(name: "Old Kit", package: "kit")]), .target(name: "Till")]
                )

                """

            private static func stage() async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.manifest, to: "shop/Package.swift")
                try stage.write("import Old_Kit\nlet a = old(1)\nlet b = old(1)\nimport Till\n", to: "shop/Sources/Shop/Shop.swift")
                try stage.write("let c = 1\n", to: "shop/Sources/Till/Till.swift")
                let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "cd \"$1\" && git init -q && git add .", "sh", "\(stage.root)/shop"])
                #expect(made.code == 0, "\(made.err)")
                try stage.write("let a = old(1)\n", to: "shop/Untracked.swift")
                let place = "shop/Sources/Shop/Shop.swift"
                try stage.write(
                    """
                    \(place):2:9: warning: 'old' is deprecated: renamed to 'new'
                    \(place):3:1: error: 'other' has been renamed to 'new'
                    shop/Gone.swift:1:1: warning: 'old' is deprecated: renamed to 'new'

                    """,
                    to: "build.log"
                )
                return stage
            }

            @Test
            func `the sites of a log and the lines of a map are applied to tracked files, and what does not fit is refused`() async throws {
                let stage = try await Self.stage()
                try stage.write("product: Old Kit => Kit\nmodule: Old_Kit => Kit\nmodule: Till => Desk\nkind: a => b\n", to: "map.txt")
                let ended = try await stage.run("rename", "--log", "build.log", "--map", "map.txt", "shop", exit: 1)
                let shop = "\(stage.root)/shop"
                #expect(ended.out.contains("refused map.txt: line 4: the kind is `product`, `module`, `trait`, `type`, `nest` or `member`, not `kind`\n"))
                #expect(ended.out.contains("refused \(shop)/Package.swift: module: Till => Desk: the package declares Till\n"))
                #expect(ended.out.contains("renamed \(shop)/Sources/Shop/Shop.swift:2:9: old -> new\n"))
                #expect(ended.out.contains("refused \(shop)/Sources/Shop/Shop.swift:3:1: other -> new: "))
                #expect(ended.out.hasSuffix("rule codes rename: 1 sites renamed, 3 refused, 2 files written\n"))
                #expect(try stage.text("shop/Sources/Shop/Shop.swift") == "import Kit\nlet a = new(1)\nlet b = old(1)\nimport Till\n")
                #expect(try stage.text("shop/Package.swift") == Self.manifest.replacing("Old Kit", with: "Kit"))
                #expect(try stage.text("shop/Untracked.swift") == "let a = old(1)\n")
            }

            @Test
            func `a run in which every site is applied succeeds, and leaves the files no rename names`() async throws {
                let stage = try await Self.stage()
                try stage.write("shop/Sources/Shop/Shop.swift:2:9: warning: 'old' is deprecated: renamed to 'new'\n", to: "build.log")
                let ended = try await stage.run("rename", "--log", "build.log", "shop")
                #expect(ended.out.hasSuffix("rule codes rename: 1 sites renamed, 0 refused, 1 files written\n"))
                #expect(try stage.text("shop/Sources/Shop/Shop.swift") == "import Old_Kit\nlet a = new(1)\nlet b = old(1)\nimport Till\n")
            }

            @Test
            func `a directory that is not there is named, and the others are renamed`() async throws {
                let stage = try await Self.stage()
                let ended = try await stage.run("rename", "gone", "shop", exit: 1)
                #expect(ended.out == "refused gone: not a directory\nrule codes rename: 0 sites renamed, 1 refused, 0 files written\n")
            }

            @Test
            func `a log that is not there, and a directory that is no checkout, end the run`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("", to: "plain/a.swift")
                let lost = try await stage.run("rename", "--log", "gone.log", "plain", exit: 2)
                #expect(lost.err.contains("rule codes rename: "))
                #expect(lost.err.contains("cannot resolve gone.log: "))
                let plain = try await stage.run("rename", "plain", exit: 2)
                #expect(plain.err.contains("cannot list the files of \(stage.root)/plain: "))
            }

            @Test
            func `a file that cannot be read or written is named`() throws {
                let stage = try Fleet.Application.Stage()
                let folder = try Fleet.Application.Rename.path(stage.root)
                let unread = #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Rename.text(at: folder) }
                #expect(unread.map { "\($0)".contains("cannot read \(stage.root): ") } == true)
                let unwritten = #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Rename.write("a", to: folder) }
                #expect(unwritten.map { "\($0)".contains("cannot write \(stage.root): ") } == true)
            }
        #endif
    }
#endif
