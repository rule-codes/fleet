#if Command
    import Fleet
    import Fleet_Rename
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Rename.Map Tests` {
        @Test func `a trait is renamed in the dependency on its package only`() throws {
            let map = try Fleet.Rename.Map(parsing: "trait: buffer Shared => Sharing\n")
            let manifest = """
                let package = Package(name: "queue", dependencies: [
                    .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: ["Ring", "Shared"]),
                    .package(url: "https://github.com/rule-codes/memory.git", branch: "main", traits: ["Shared"]),
                ])
                """
            #expect(
                map.manifest(manifest) == """
                    let package = Package(name: "queue", dependencies: [
                        .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: ["Ring", "Sharing"]),
                        .package(url: "https://github.com/rule-codes/memory.git", branch: "main", traits: ["Shared"]),
                    ])
                    """
            )
        }

        @Test func `a trait given with a condition is renamed too`() throws {
            let map = try Fleet.Rename.Map(parsing: "trait: buffer Shared => Sharing\n")
            let manifest = """
                let package = Package(name: "binary", dependencies: [
                    .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: [
                        .trait(name: "Linear", condition: .when(traits: ["Parser"])),
                        .trait(name: "Shared", condition: .when(traits: ["Shared"])),
                    ]),
                ])
                """
            #expect(
                map.manifest(manifest) == """
                    let package = Package(name: "binary", dependencies: [
                        .package(url: "https://github.com/rule-codes/buffer", branch: "main", traits: [
                            .trait(name: "Linear", condition: .when(traits: ["Parser"])),
                            .trait(name: "Sharing", condition: .when(traits: ["Shared"])),
                        ]),
                    ])
                    """
            )
        }

        @Test func `a product is renamed and a copy it makes is removed`() throws {
            let map = try Fleet.Rename.Map(
                parsing: """
                    # pair: the two products that only re-exported Pair
                    product: Pair Foundation Integration => Pair
                    product: Buffer Shared => Buffer Sharing
                    """
            )
            let manifest = """
                .target(
                    name: "Deque",
                    dependencies: [
                        .product(name: "Pair", package: "pair"),
                        .product(name: "Pair Foundation Integration", package: "pair"),
                        .product(name: "Buffer Shared", package: "buffer"),
                    ]
                )
                """
            #expect(
                map.manifest(manifest) == """
                    .target(
                        name: "Deque",
                        dependencies: [
                            .product(name: "Pair", package: "pair"),
                            .product(name: "Buffer Sharing", package: "buffer"),
                        ]
                    )
                    """
            )
        }

        @Test func `a module line is owned by the package that declares the module`() throws {
            let map = try Fleet.Rename.Map(parsing: "module: HTML_Rendering_Core => HTML_Render\n")
            let manifest = #"let t = [Target.target(name: "HTML Rendering Core")]"#
            #expect(map.owned(by: manifest) == ["HTML_Rendering_Core"])
            #expect(map.owned(by: #"let t = [Target.target(name: "Other")]"#).isEmpty)
            #expect(map.owned(by: #"let p = [.package(name: "HTML Rendering Core", path: "a")]"#).isEmpty)
        }

        @Test func `a map line of an unknown kind is refused and the rest is read`() throws {
            let map = try Fleet.Rename.Map(parsing: "target: A => B\nproduct: C => D\n")
            #expect(map.products == ["C": "D"])
            #expect(map.refused == ["line 1: the kind is `product`, `module`, `trait`, `type`, `nest` or `member`, not `target`"])
        }

        @Test func `a map line that is not a rename is an error`() {
            #expect(throws: Fleet.Error.self) { try Fleet.Rename.Map(parsing: "product Pair => Pair\n") }
        }

        @Test func `a map line whose arrow stands before its colon is an error`() {
            #expect(throws: Fleet.Error.self) { try Fleet.Rename.Map(parsing: "Pair => Pair: Other\n") }
        }

        @Test(arguments: ["product: => Pair", "product: Pair =>", "trait: Shared => Sharing"])
        func `a map line that leaves a name out is an error`(line: Swift.String) {
            #expect(throws: Fleet.Error.self) { try Fleet.Rename.Map(parsing: line) }
        }

        @Test func `a module is not renamed to a path`() throws {
            let map = try Fleet.Rename.Map(parsing: "module: Ring => Buffer.Ring\n")
            #expect(map.modules.isEmpty)
            #expect(map.refused == ["line 1: `Buffer.Ring` is no module name: module: Ring => Buffer.Ring"])
        }

        @Test func `a manifest and a source that hold no name of the map stay as they are`() throws {
            let text = "let package = Package(name: \"a\", targets: [.target(name: \"A\", dependencies: [.product(name: \"B\", package: \"b\")])])\n"
            #expect(try Fleet.Rename.Map(parsing: "module: Ring => Loop").manifest(text) == text)
            #expect(try Fleet.Rename.Map(parsing: "product: Ring => Loop").manifest(text) == text)
            #expect(try Fleet.Rename.Map(parsing: "product: Ring => Loop").modules.isEmpty)
        }

        @Test func `a trait is renamed for a package named by its folder, and only where it is a trait`() throws {
            let map = try Fleet.Rename.Map(parsing: "trait: buffer Shared => Sharing\n")
            let manifest = #"let d = [.package(path: "../Buffer", traits: [.other(name: "Shared"), "Shared"]), .package(path: "", traits: ["Shared"])]"#
            #expect(
                map.manifest(manifest)
                    == #"let d = [.package(path: "../Buffer", traits: [.other(name: "Shared"), "Sharing"]), .package(path: "", traits: ["Shared"])]"#
            )
        }

        @Test func `a dependency that takes no trait, and a trait written without a name, stay as they are`() throws {
            let map = try Fleet.Rename.Map(parsing: "trait: buffer Shared => Sharing\n")
            let manifest = #"let d = [.package(path: "../Buffer"), .package(path: "../Buffer", traits: [.trait(condition: c), "Shared"])]"#
            #expect(map.manifest(manifest) == #"let d = [.package(path: "../Buffer"), .package(path: "../Buffer", traits: [.trait(condition: c), "Sharing"])]"#)
        }
    }
#endif
