#if Command
    import Source
    import Source_Swift
    import File_System
    import Package
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Scratch Tests` {
        static let manifest = """
            let package = Package(
                name: "kit",
                products: [
                    .library(name: "Kit", targets: ["Kit"]),
                    .library(name: "Kit Test Support", targets: ["Kit Test Support"]),
                ],
                targets: [
                    .target(name: "Kit"),
                    .target(name: "Kit Test Support", path: "Tests/Kit Test Support"),
                ]
            )
            """

        @Test
        func `a file of the package's own tests is copied under a name of its own, and its errors keep their place`() throws {
            #expect(Fleet.Counted.Scratch.own("Kit/Leaf.swift") == "Own/Kit/Own Kit Leaf.swift")
            #expect(Fleet.Counted.Scratch.written("Kit/Leaf.swift") == "Written/Kit/Written Kit Leaf.swift")
            let copied = Fleet.Counted.Scratch.own("let a = 1", from: File.Path(#"/w/a "b"\c.swift"#))
            #expect(copied == #"#sourceLocation(file: "/w/a \"b\"\\c.swift", line: 1)"# + "\nlet a = 1")
        }

        @Test
        func `a target is taken from the library that is not dynamic, though the dynamic one is listed first`() {
            let read = Fleet.Counted.Manifest(
                """
                let package = Package(
                    name: "kit",
                    products: [
                        .library(name: "_KitDynamic", type: .dynamic, targets: ["Kit", "Kit Core"]),
                        .library(name: "Kit", targets: ["Kit"]),
                    ]
                )
                """
            )
            #expect(read.libraries.map(\.product) == ["Kit", "_KitDynamic"])
            #expect(read.libraries.map(\.target) == ["Kit", "Kit Core"])
            #expect(read.libraries.map(\.dynamic) == [false, true])
        }

        @Test
        func `an origin that is a folder is told from an address`() {
            let folders = [
                "/work/kit\n": "/work/kit", "/work/kit/.": "/work/kit/.", "../kit": "/work/second/../kit", "file:///work/kit": "/work/kit",
            ]
            for (remote, folder) in folders {
                #expect(Fleet.Counted.Scratch.folder(ofRemote: remote, in: "/work/second") == folder)
            }
            for remote in ["https://github.com/rule-works/kit.git\n", "git@github.com:rule-works/kit.git", ""] {
                #expect(Fleet.Counted.Scratch.folder(ofRemote: remote, in: "/work/second") == nil)
            }
        }

        @Test
        func `a checkout is counted in edit mode, at the location its origin names, so the package has one location`() {
            for remote in [
                "https://github.com/rule-works/kit.git\n", "git@github.com:rule-works/kit.git", "http://proxy@127.0.0.1:4311/git/rule-works/kit",
            ] {
                #expect(Fleet.Counted.Scratch.location(ofRemote: remote) == "https://github.com/rule-works/kit")
            }
            #expect(Fleet.Counted.Scratch.location(ofRemote: "") == nil)
            let read = Fleet.Counted.Manifest(Self.manifest)
            let scratch = Fleet.Counted.Scratch.manifest(
                package: "kit",
                libraries: read.libraries,
                traits: ["Fast"],
                location: "https://github.com/rule-works/kit"
            )
            #expect(scratch.contains(".package(url: \"https://github.com/rule-works/kit\", branch: \"main\", traits: [\"Fast\"]),"))
            #expect(!scratch.contains(".package(path:"))
            #expect(!scratch.contains("rule-codes/kit"))
            #expect(scratch.contains(".product(name: \"Kit\", package: \"kit\"),"))
            #expect(scratch.contains(".package(url: \"https://github.com/rule-codes/benchmark\", branch: \"main\"),"))
            let unpushed = Fleet.Counted.Scratch.manifest(package: "kit", libraries: read.libraries, checkout: "/work/Kit")
            #expect(unpushed.contains(".package(path: \"/work/Kit\"),"))
            #expect(!unpushed.contains("github.com/rule-codes/kit"))
            let edit = Fleet.Counted.Scratch.edit(package: "kit", checkout: "/work/Kit-Checkout", scratch: "/w/allocations")
            #expect(edit.edit == ["swift", "package", "--package-path", "/w/allocations", "edit", "kit", "--path", "/work/Kit-Checkout"])
            #expect(edit.unedit == ["swift", "package", "--package-path", "/w/allocations", "unedit", "--force", "kit"])
        }

        @Test
        func `the scratch test target takes each Test Support product of the counted package`() {
            let read = Fleet.Counted.Manifest(Self.manifest)
            #expect(read.support == ["Kit Test Support"])
            #expect(read.libraries.map(\.target) == ["Kit"])
            let scratch = Fleet.Counted.Scratch.manifest(package: "kit", libraries: read.libraries, support: read.support)
            #expect(scratch.contains(".product(name: \"Kit Test Support\", package: \"kit\"),"))
            #expect(scratch.contains(".package(url: \"https://github.com/rule-codes/kit\", branch: \"main\"),"))
        }

        @Test
        func `a record in plain form names its declaration, and overloads need their signature`() {
            let source = """
                extension `Kit Core`.Picker {
                    public init(selected: Int) {}
                    public init(selected: String) {}
                    public func pick(_ index: Swift.Int) -> Int { index }
                }
                """
            let declarations = Source::Source.Swift.declarations(in: source).map {
                Source::Source.Swift.Declaration(
                    kind: $0.kind,
                    owner: "`Kit Core`.Picker",
                    name: $0.name,
                    parameters: $0.parameters,
                    result: $0.result
                )
            }
            let entries = Source::Source.Swift.entries(
                recorded: ["Kit Core.Picker.init(selected: Swift.Int)", "Kit Core.Picker.pick(_:)", "Kit Core.Picker.init(selected:)"],
                in: declarations
            )
            #expect(entries["Kit Core.Picker.init(selected: Swift.Int)"] == "`Kit Core`.Picker.init(selected: Int)")
            #expect(entries["Kit Core.Picker.pick(_:)"] == "`Kit Core`.Picker.pick(_:)")
            #expect(entries["Kit Core.Picker.init(selected:)"] == "Kit Core.Picker.init(selected:)")
        }

        @Test
        func `a location's identity is its last part in small letters, without git's ending`() {
            let identities = ["https://github.com/rule-codes/Kit.git", "../Kit/", "Kit", "", "/"].map(Fleet.Counted.Scratch.identity(of:))
            #expect(identities == ["kit", "kit", "kit", "", "/"])
        }

        @Test
        func `a remote needs an owner and a name`() {
            #expect(Fleet.Counted.Scratch.location(ofRemote: "https://github.com/rule-works/kit.git//") == "https://github.com/rule-works/kit")
            #expect(Fleet.Counted.Scratch.location(ofRemote: "rule-works/kit") == "https://github.com/rule-works/kit")
            #expect(Fleet.Counted.Scratch.location(ofRemote: "kit") == nil)
        }

        @Test
        func `a hand-written file keeps its folders in its name`() {
            #expect(Fleet.Counted.Scratch.written("Deep/a.swift") == "Written/Deep/Written Deep a.swift")
        }

        @Test
        func `the scratch package names each dependency once, by identity in order`() {
            let library = Fleet.Counted.Manifest(Self.manifest).libraries
            let zinc = "https://github.com/rule-codes/zinc"
            let scratch = Fleet.Counted.Scratch.manifest(
                package: "benchmark",
                libraries: library,
                support: ["Aid"],
                products: ["Kit": ["Kit", "Kit Core", "Aid"]],
                foreign: ["Kit": [(product: "Zinc", location: zinc), (product: "Zinc Core", location: zinc), (product: "B", location: "/w/benchmark")]]
            )
            let dependencies = scratch.split(separator: "\n").filter { $0.contains(".package(url") }.map { $0.drop { $0 == " " } }
            #expect(
                dependencies == [
                    ".package(url: \"https://github.com/rule-codes/apple-darwin\", branch: \"main\"),",
                    ".package(url: \"https://github.com/rule-codes/benchmark\", branch: \"main\"),",
                    ".package(url: \"https://github.com/rule-codes/linux-kernel\", branch: \"main\"),", ".package(url: \"\(zinc)\", branch: \"main\"),",
                ]
            )
            let products = scratch.split(separator: "\n").filter { $0.contains("package: \"zinc\"") || $0.contains("package: \"benchmark\"") }.map { $0.drop { $0 == " " } }
            #expect(
                products == [
                    ".product(name: \"Kit\", package: \"benchmark\"),", ".product(name: \"Kit Core\", package: \"benchmark\"),",
                    ".product(name: \"Zinc\", package: \"zinc\"),", ".product(name: \"Zinc Core\", package: \"zinc\"),",
                    ".product(name: \"B\", package: \"benchmark\"),", ".product(name: \"Aid\", package: \"benchmark\"),",
                    ".product(name: \"Benchmark\", package: \"benchmark\"),",
                ]
            )
        }

        @Test
        func `a target takes the products of the other targets whose modules it imports`() {
            let libraries = Fleet.Counted.Manifest(
                "let package = Package(products: [.library(name: \"Kit\", targets: [\"Kit\", \"Kit Core\"]), .library(name: \"Zinc\", targets: [\"Zinc\"]), .library(name: \"Air\", targets: [\"Air\"])])"
            ).libraries
            let products = Fleet.Counted.Scratch.products(libraries, imported: ["Kit": ["Kit", "Kit_Core", "Zinc", "Air", "Far"], "Zinc": ["Zinc"]])
            #expect(products == ["Kit": ["Air", "Kit", "Zinc"]])
        }
    }
#endif
