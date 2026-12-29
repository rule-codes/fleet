#if Manifest
    import Git
    import Path
    import SwiftParser
    import SwiftSyntax
    import Testing

    @testable import Fleet_Manifest

    extension Manifest.Graph {
        @Suite struct Test {
            static func graph(_ text: Swift::String) -> Manifest.Graph { Manifest.Graph(tree: Parser.parse(source: text)) }

            static func targets(_ list: Swift::String, accessors: Swift::String = "") -> Manifest.Graph {
                graph("let package = Package(name: \"sample\", targets: [\(list)])\n\(accessors)")
            }

            static func edges(_ list: Swift::String, accessors: Swift::String = "") -> [Manifest.Graph.Edge] {
                targets(".target(name: \"Sample\", dependencies: [\(list)])", accessors: accessors).targets.first?.edges ?? []
            }

            static func shape(_ list: Swift::String, accessors: Swift::String = "") -> Swift::String? {
                targets(".target(name: \"Sample\", dependencies: [\(list)])", accessors: accessors).unhandledSourceShape
            }

            static func dependency(_ call: Swift::String) throws -> Manifest.Graph.Dependency {
                let graph = graph("let package = Package(name: \"sample\", dependencies: [\(call)])")
                #expect(graph.dependencies.count == 1)
                return try #require(graph.dependencies.first)
            }

            static func text(at position: AbsolutePosition?, in text: Swift::String) throws -> Swift::String {
                let offset = try #require(position).utf8Offset
                return Swift::String(decoding: text.utf8.dropFirst(offset), as: UTF8.self)
            }

            @Test func `a package's name and its position are read, through an accessor too`() throws {
                let text = "let package = Package( name: .sample)\nextension String { static let sample = \"sample\" }"
                let graph = Self.graph(text)
                #expect(graph.name == "sample")
                #expect(try Self.text(at: graph.position, in: text).hasPrefix(".sample)"))
                #expect(graph.unhandledSourceShape == nil)
                let bare = Self.graph("let package = Package(targets: [])")
                #expect(bare.name == nil)
                #expect(bare.position == nil)
                #expect(Self.graph("let package = Other(name: \"sample\")").name == nil)
            }

            @Test func `a library and an executable are listed apart, each with its targets and whether it is dynamic`() throws {
                let text = """
                    let package = Package(
                        name: "sample",
                        products: [
                            .library(name: "Sample", type: .dynamic, targets: ["Sample", .core]),
                            .library(name: "Static", type: .static, targets: ["Sample"]),
                            .library(name: "Plain", targets: []),
                            .executable(name: "tool", targets: ["Tool"]),
                            .library(targets: ["Unnamed"]),
                            .library(name: "Untargeted"),
                        ]
                    )
                    extension Swift.String { static var core: Self { "Sample Core" } }
                    """
                let graph = Self.graph(text)
                #expect(graph.products.map(\.name) == ["Sample", "Static", "Plain"])
                #expect(graph.products.map(\.targets) == [["Sample", "Sample Core"], ["Sample"], []])
                #expect(graph.products.map(\.dynamic) == [true, false, false])
                #expect(graph.executables.map(\.name) == ["tool"])
                #expect(graph.executables.map(\.targets) == [["Tool"]])
                #expect(try Self.text(at: graph.products.first?.position, in: text).hasPrefix("\"Sample\", type"))
                #expect(graph.unhandledSourceShape == nil)
            }

            @Test func `a product whose targets are computed is left out, and the graph says so`() {
                let graph = Self.graph("let package = Package(products: [.library(name: \"A\", targets: all), .library(name: \"B\", targets: rest)])")
                #expect(graph.products.isEmpty)
                #expect(graph.unhandledSourceShape == "computed product targets 'all'")
            }

            @Test func `each factory gives its kind of target, and a target of C says so`() throws {
                let text = """
                    let package = Package(name: "sample", targets: [
                        .target(name: "Sample"),
                        .macro(name: "Sample Macro"),
                        .executableTarget(name: "Tool"),
                        .testTarget(name: "Sample Tests"),
                        .systemLibrary(name: "CSystem"),
                        .binaryTarget(name: "Binary", path: "Binary.xcframework"),
                        .target(name: "CHeaders", publicHeadersPath: "include"),
                        .target(name: "CSample", cSettings: []),
                        .target(name: "CXXSample", cxxSettings: []),
                        .target(x, name: "Plain"),
                        .plugin(name: "Plugin", capability: .buildTool()),
                        .target(path: "Unnamed"),
                    ])
                    """
                let graph = Self.graph(text)
                #expect(
                    graph.targets.map(\.name)
                        == ["Sample", "Sample Macro", "Tool", "Sample Tests", "CSystem", "Binary", "CHeaders", "CSample", "CXXSample", "Plain", "Plugin"]
                )
                #expect(graph.targets.map(\.kind) == [.regular, .macro, .executable, .test, .other, .other, .regular, .regular, .regular, .regular, .other])
                #expect(graph.targets.filter(\.c).map(\.name) == ["CSystem", "CHeaders", "CSample", "CXXSample"])
                #expect(try Self.text(at: graph.targets.first?.position, in: text).hasPrefix("\"Sample\")"))
            }

            @Test func `a target stands where it says, else in the folder of its kind`() {
                let graph = Self.targets(".target(name: \"A\", path: \"Elsewhere/A\"), .target(name: \"B\"), .testTarget(name: \"B Tests\"), .target(name: \"C\", path: place)")
                #expect(graph.targets.map(\.path?.string) == ["Elsewhere/A", nil, nil, nil])
                #expect(graph.targets.map { $0.directory.map { "\($0)" } } == ["Elsewhere/A", "Sources/B", "Tests/B Tests", "Sources/C"])
            }

            @Test func `each way to name a dependency of a target gives its edge`() throws {
                let edges = Self.edges(
                    "\"Core\", .target(name: \"Core\"), .byName(name: \"Core\"), .byName(\"Text\"), .product(name: \"Byte\", package: \"byte\"), .product(name: \"Byte\"), .shared",
                    accessors: """
                        extension Target.Dependency {
                            static let shared: Self = .product(name: .shared, package: "shared")
                        }
                        extension String { static let shared = "Shared" }
                        let core = Target.target(name: "Core")
                        """
                )
                #expect(
                    edges.map(\.reference) == [
                        .target("Core"), .target("Core"), .target("Core"), .product("Text", package: "Text"), .product("Byte", package: "byte"),
                        .product("Byte", package: "Byte"), .product("Shared", package: "shared"),
                    ]
                )
                #expect(!edges.contains { $0.gated })
            }

            @Test func `an edge stands at its element, and names the traits it waits for`() throws {
                let text = """
                    let package = Package(name: "sample", targets: [
                        .target(name: "Sample", dependencies: [
                            .product(name: "Byte", package: "byte", condition: .when(traits: ["Byte", .text])),
                            .target(name: "Core", condition: .when(platforms: [.linux])),
                            .target(name: "Rest", condition: always),
                            .target(name: "Last", condition: .unless(traits: ["Byte"])),
                        ])
                    ])
                    extension String { static let text = "Text" }
                    """
                let edges = try #require(Self.graph(text).targets.first).edges
                #expect(edges.map(\.traits) == [["Byte", "Text"], [], [], []])
                #expect(edges.map(\.gated) == [true, false, false, false])
                #expect(try Self.text(at: edges.first?.position, in: text).hasPrefix(".product(name: \"Byte\""))
            }

            @Test(arguments: [
                ("\"\\(name)\"", "interpolated target dependency '\"\\(name)\"'"),
                (".shared", "unresolved target dependency accessor 'shared'"),
                ("name", "unhandled target dependency 'name'"),
                (".other(name: \"A\")", "unhandled target dependency '.other(name: \"A\")'"),
                (".target(name: .shared)", "unresolved manifest string accessor 'shared'"),
                (".product(name: .shared, package: \"a\")", "unresolved manifest string accessor 'shared'"),
            ])
            func `a dependency that cannot be read is left out, and the first is named`(list: Swift::String, shape: Swift::String) {
                #expect(Self.edges(list).isEmpty)
                #expect(Self.shape(list) == shape)
                #expect(Self.shape(list + ", last") == shape)
            }

            @Test func `a dependency without a name is left out in silence`() {
                #expect(Self.edges(".target(condition: nil), .product(package: \"a\")").isEmpty)
                #expect(Self.shape(".target(condition: nil), .product(package: \"a\")") == nil)
            }

            @Test func `an accessor that names itself ends`() {
                let accessors = "extension Target.Dependency { static let a: Self = .b\nstatic let b: Self = .a }"
                #expect(Self.edges(".a", accessors: accessors).isEmpty)
                #expect(Self.shape(".a", accessors: accessors) == "unresolved target dependency accessor 'a'")
            }

            @Test func `what a test target cannot say is no gap of the graph, but what another target cannot say is`() {
                #expect(Self.targets(".testTarget(name: \"A Tests\", dependencies: all)").unhandledSourceShape == nil)
                #expect(Self.targets(".target(name: \"A\", dependencies: all)").unhandledSourceShape == "computed target dependencies 'all'")
                let both = Self.targets(".target(name: \"A\", dependencies: all), .testTarget(name: \"A Tests\", dependencies: rest), .target(name: \"B\", dependencies: last)")
                #expect(both.targets.map(\.name) == ["A", "A Tests", "B"])
                #expect(both.unhandledSourceShape == "computed target dependencies 'all'")
            }

            @Test func `a dependency is known by the last part of its address, in lower case`() throws {
                let address = try Self.dependency(".package(url: \"https://github.com/Rule-Codes/Byte.git\", branch: \"main\")")
                #expect(address.identity == "byte")
                #expect(address.location == Git.Remote.Location(rawValue: "https://github.com/Rule-Codes/Byte.git"))
                #expect(address.location != nil)
                #expect(address.path == nil)
                #expect(address.name == nil)
                #expect(!address.traits)
                #expect(address.requested.isEmpty)
                #expect(address.position.utf8Offset == "let package = Package(name: \"sample\", dependencies: [".utf8.count)

                let folder = try Self.dependency(".package(name: \"Near\", path: \"../Near.By\")")
                #expect(folder.identity == "near.by")
                #expect(folder.name == "near")
                #expect(folder.path?.string == "../Near.By")
                #expect(folder.location == nil)

                let registry = try Self.dependency(".package(id: \"Rule.Byte\", from: \"1.0.0\")")
                #expect(registry.identity == "byte")
                #expect(registry.location == nil)
                #expect(registry.path == nil)
            }

            @Test(arguments: [(".package(x, url: \"a/Byte\")", "byte"), (".package(url: \"/\")", ""), (".package(id: \".\")", "")])
            func `an address is found among other arguments, and one without a last part gives no name`(call: Swift::String, identity: Swift::String) throws {
                #expect(try Self.dependency(call).identity == identity)
            }

            @Test func `a dependency without a readable address is left out`() {
                #expect(Self.graph("let package = Package(dependencies: [.package(url: address, branch: \"main\"), .package(name: \"a\")])").dependencies.isEmpty)
            }

            @Test func `the traits a dependency is asked for are the names it states`() throws {
                let call = ".package(url: \"https://a.b/c\", branch: \"main\", traits: [\"A\", .trait(name: \"B\", condition: nil), .defaults, .other(name: \"C\"), \"\\(d)\", .trait(name: e)])"
                let named = try Self.dependency(call)
                #expect(named.traits)
                #expect(named.requested == ["A", "B"])
                let computed = try Self.dependency(".package(url: \"https://a.b/c\", branch: \"main\", traits: all)")
                #expect(computed.traits)
                #expect(computed.requested.isEmpty)
            }

            @Test func `the package a plugin comes from is noted`() {
                let graph = Self.targets(".target(name: \"A\", plugins: [.plugin(name: \"P\", package: \"Tool\"), .plugin(name: \"Q\")])")
                #expect(graph.pluginPackages == ["tool"])
            }

            @Test func `a package's traits, its defaults and what a trait turns on`() {
                let graph = Self.graph(
                    """
                    let package = Package(name: "sample", traits: [
                        "Plain",
                        .trait(name: "A", enabledTraits: ["B"]),
                        .trait(name: "B", enabledTraits: ["A", "C"]),
                        .trait(name: "C"),
                        .trait(name: "Off"),
                        .trait(description: "unnamed", enabledTraits: ["C"]),
                        .default(enabledTraits: ["A"]),
                        rest,
                    ])
                    """
                )
                #expect(graph.traits == ["Plain", "A", "B", "C", "Off"])
                #expect(graph.defaults == ["A"])
                #expect(graph.enabled == ["A": ["B"], "B": ["A", "C"]])
                #expect(graph.defaultTraits == ["A", "B", "C"])
                #expect(Self.graph("let package = Package(name: \"sample\", traits: all)").traits.isEmpty)
            }

            @Test func `the closure of a target follows its ungated edges, and its packages are those they name`() {
                let graph = Self.targets(
                    """
                    .target(name: "A", dependencies: ["B", .target(name: "C", condition: .when(traits: ["T"])), .product(name: "X", package: "x")]),
                    .target(name: "B", dependencies: ["A", .product(name: "Y", package: "y"), .product(name: "Z", package: "z", condition: .when(traits: ["T"]))]),
                    .target(name: "C"),
                    """
                )
                #expect(graph.closure(of: "A") == ["A", "B"])
                #expect(graph.closure(of: "C") == ["C"])
                #expect(graph.closure(of: "Absent") == ["Absent"])
                #expect(graph.packages(reachedBy: ["A", "B", "Absent"]) == ["x", "y"])
                #expect(graph.target(named: "B")?.name == "B")
                #expect(graph.target(named: "Absent") == nil)
            }

            @Test func `the macros a target implements, and the group a macro makes`() {
                let graph = Self.targets(
                    """
                    .target(name: "Core"),
                    .macro(name: "M", dependencies: ["Core", .product(name: "S", package: "s")]),
                    .target(name: "Front", dependencies: ["M"]),
                    .testTarget(name: "M Tests", dependencies: ["M"]),
                    .macro(name: "N"),
                    .target(name: "Other", dependencies: ["Core"]),
                    """
                )
                #expect(graph.macros(implementedBy: "Core") == ["M"])
                #expect(graph.macros(implementedBy: "Front") == [])
                for name in ["Core", "M", "Front"] { #expect(graph.macroGroup(of: name) == ["Core", "M", "Front"], "\(name)") }
                #expect(graph.macroGroup(of: "M Tests") == ["M Tests"])
                #expect(graph.macroGroup(of: "N") == ["N"])
                #expect(graph.macroGroup(of: "Other") == ["Other"])
            }
        }
    }
#endif
