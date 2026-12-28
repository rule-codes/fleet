#if Command && !os(Windows)
    import File_System
    import Path
    import Fleet
    import Fleet_Checkout
    @testable import Fleet_Delivery
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Delivery {
        @Suite struct Test {
            @Test func `repository, dependencies, target and kind`() throws {
                let scratch = try Fleet.Shell.Scratch()
                let paths = ["Sources/Shop SQL/Order.swift", "Tests/Shop Tests/A.swift", "Package.swift"].map { scratch.package + "/" + $0 }
                #expect(
                    Fleet.Delivery.Work.written(paths, origins: []).map(\.checkout.query) == [
                        "repository=rule-codes/shop&dependency=json&dependency=sql&target=Shop%20SQL&target=Shop%20Tests&kind=manifest&kind=source&kind=test"
                            + "&leaf=root&store=true&read=Shop&read=Shop%20SQL&own=Shop%20SQL/sql&reach=Shop%20SQL/sql&read=Shop%20Tests&reach=Shop%20Tests/sql&tested=Shop%20Tests/Shop"
                    ]
                )
            }

            @Test(arguments: [
                (
                    "mkdir -p /new/shop && cd /new/shop && git init -q && git remote add origin https://github.com/coenttb/shop.git "
                        + "&& cat > Package.swift <<'EOF'\nx\nEOF",
                    "repository=coenttb/shop&kind=manifest"
                ),
                (
                    "cd /new/shop\ngit init\ngit remote add origin git@github.com:coenttb/shop.git\ncat > 'Sources/Shop SQL/A.swift' <<'EOF'\nx\nEOF",
                    "repository=coenttb/shop&target=Shop%20SQL&kind=source"
                ),
                ("cd /new && git clone -q https://github.com/rule-codes/json && echo x > /new/json/Package.swift", "repository=rule-codes/json&kind=manifest"),
                ("gh repo clone coenttb/shop /new/other -- -q; echo x > /new/other/Package.swift", "repository=coenttb/shop&kind=manifest"),
                ("git -C /new/shop remote add origin https://github.com/coenttb/shop; echo x > /new/shop/Package.swift", "repository=coenttb/shop&kind=manifest"),
                ("git clone https://github.com/apple/swift-nio /new/nio; echo x > /new/nio/Package.swift", ""),
                ("git clone https://github.com/coenttb/shop /new/shop; echo x > /elsewhere/A.swift", ""),
                ("echo 'git remote add origin https://github.com/coenttb/shop' > /new/shop/Package.swift", ""),
            ])
            func `a repository made by the same command is known`(command: Swift.String, query: Swift.String) throws {
                let fixture = try Fixture()
                let works = fixture.hook { _ in nil }.works(fixture.bash(command, in: .init("/")))
                #expect(works.map(\.checkout.query).joined() == query)
            }

            @Test func `the folder of a nested package is in the query, and none for the package at the top`() throws {
                let scratch = try Fleet.Shell.Scratch()
                try scratch.make("shop/shop-app/Package.swift", "")
                let nested = Fleet.Delivery.Work.written([scratch.package + "/shop-app/Sources/Shop App/Shop.Launch.swift"], origins: [])
                #expect(nested.map(\.checkout.query) == ["repository=rule-codes/shop&folder=shop-app&target=Shop%20App&kind=source&leaf=app&inferred=true"])
                let top = Fleet.Delivery.Work.written([scratch.package + "/Sources/Shop/Shop.swift"], origins: [])
                #expect(top.map(\.checkout.query) == ["repository=rule-codes/shop&dependency=json&dependency=sql&target=Shop&kind=source&leaf=root&store=true&read=Shop"])
            }

            @Test func `a source file named as a manifest is no manifest`() throws {
                let scratch = try Fleet.Shell.Scratch()
                try scratch.make("shop/Sources/Package/Package.swift", "let a = 1")
                #expect(
                    Fleet.Delivery.Work.written([scratch.package + "/Sources/Package/Package.swift"], origins: []).map(\.checkout.query)
                        == ["repository=rule-codes/shop&dependency=json&dependency=sql&target=Package&kind=source&leaf=root&store=true"]
                )
                try scratch.make("shop/inner/Package.swift", "")
                let inner = ["inner/Package.swift", "inner/Sources/A/B.swift"].map { scratch.package + "/" + $0 }
                #expect(
                    Fleet.Delivery.Work.written(inner, origins: []).map(\.checkout.query)
                        == ["repository=rule-codes/shop&folder=inner&target=A&kind=manifest&kind=source&leaf=other"]
                )
            }

            @Test func `another owner's repository, build output and other files are not asked about`() throws {
                let other = try Fleet.Shell.Scratch(origin: "https://github.com/pointfreeco/shop")
                #expect(Fleet.Delivery.Work.written([other.package + "/Sources/A/B.swift"], origins: []).isEmpty)
                let ours = try Fleet.Shell.Scratch()
                let paths = [ours.package + "/.build/checkouts/a/B.swift", ours.package + "/README.md", ours.root.path.description + "/B.swift"]
                #expect(Fleet.Delivery.Work.written(paths, origins: []).isEmpty)
            }

            @Test func `a digest is sixteen digits of FNV-1a, so the store's files stay valid`() {
                #expect(Fleet.Delivery.digest("") == "cbf29ce484222325")
                #expect(Fleet.Delivery.digest("a") == "af63dc4c8601ec8c")
            }

            @Test(arguments: [
                ("cd /new && git clone -b main --depth 1 https://github.com/coenttb/shop && echo x > /new/shop/Package.swift", "repository=coenttb/shop&kind=manifest"),
                ("git -C /new clone https://github.com/coenttb/shop; echo x > /new/shop/Package.swift", "repository=coenttb/shop&kind=manifest"),
                (
                    "git clone https://github.com/coenttb/shop /new/Sources/shop; echo x > /new/Sources/shop/Package.swift",
                    "repository=coenttb/shop&kind=manifest"
                ),
                ("git clone; echo x > /new/shop/Package.swift", ""), ("gh repo view coenttb/shop /new/shop; echo x > /new/shop/Package.swift", ""),
                ("git -C /new/shop remote remove origin https://github.com/coenttb/shop; echo x > /new/shop/Package.swift", ""),
                ("git -C /new/shop remote add origin https://github.com/apple/shop; echo x > /new/shop/Package.swift", ""),
                ("cp -r https://github.com/coenttb/shop /new/shop; echo x > /new/shop/Package.swift", ""),
                (
                    "git clone https://github.com/coenttb/outer /new; git clone https://github.com/coenttb/shop /new/shop; echo x > /new/shop/Package.swift",
                    "repository=coenttb/shop&kind=manifest"
                ),
                ("git clone https://github.com/coenttb/shop /new/shop; echo x > /new/shopping/Package.swift", ""),
            ])
            func `a repository is known by its clone or its remote, and by nothing else`(command: Swift.String, query: Swift.String) throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in nil }.works(fixture.bash(command, in: .init("/"))).map(\.checkout.query).joined() == query)
            }

            @Test func `a work is named by its repository and its targets`() throws {
                let scratch = try Fleet.Shell.Scratch()
                func names(_ paths: Swift.String...) -> [Swift.String] {
                    Fleet.Delivery.Work.written(paths.map { scratch.package + "/" + $0 }, origins: []).map(\.name)
                }
                #expect(names("Sources/A/B.swift", "Sources/C/D.swift") == ["rule-codes/shop (A, C)"])
                #expect(names("Package.swift") == ["rule-codes/shop"])
            }

            @Test(arguments: [".build", "DerivedData", "checkouts", "SourcePackages"])
            func `what a build puts in a folder is not asked about`(folder: Swift.String) throws {
                let scratch = try Fleet.Shell.Scratch()
                #expect(Fleet.Delivery.Work.written([scratch.package + "/\(folder)/Sources/A/B.swift"], origins: []).isEmpty)
                #expect(Fleet.Delivery.Work.written(["Sources/A/B.swift"], origins: []).isEmpty)
            }

            @Test func `an owner is known in any case, and a digest keeps its leading zeros`() throws {
                #expect(Fleet.Delivery.owned("https://github.com/CoenTTB/shop") != nil)
                #expect(Fleet.Delivery.owned("https://github.com/apple/shop") == nil)
                #expect((0..<64).map { Fleet.Delivery.digest("\($0)").count } == .init(repeating: 16, count: 64))
            }

            @Test func `a command that names no folder, and an origin without one, make no work`() throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in nil }.works(fixture.bash("git -C; echo x > /new/shop/Package.swift", in: .init("/"))).isEmpty)
                func cloned(into folder: Swift.String) -> [Fleet.Delivery.Work] {
                    let command = "git clone git@github.com:coenttb/shop.git '/new/\(folder)'; echo x > '/new/\(folder)/A.swift'"
                    return fixture.hook { _ in nil }.works(fixture.bash(command, in: .init("/")))
                }
                #expect(cloned(into: "shop").map(\.files) == [["/new/shop/A.swift"]])
                #expect(cloned(into: "a\tb").isEmpty)
            }
        }
    }
#endif
