#if Command
    import Fleet
    import Fleet_Counted
    import Package
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Counted.Manifest Tests` {
        typealias Manifest = Fleet.Counted.Manifest

        static func settings(_ written: Swift.String) -> [Swift.String]? {
            Manifest("let package = Package(name: \"kit\", products: [.library(name: \"Kit\", targets: [\"Kit\"])], targets: [.target(name: \"Kit\", swiftSettings: [\(written)])])")
                .libraries.first?.settings
        }

        @Test
        func `a manifest whose products are computed is read as SwiftPM evaluates it`() throws {
            let dump = #"""
                {"name": "kit", "toolsVersion": {"_version": "6.4.0"},
                "products": [
                    {"name": "Kit", "targets": ["Kit"], "type": {"library": ["automatic"]}}, {"name": "Low", "targets": ["Low"], "type": {"library": ["dynamic"]}},
                    {"name": "run", "targets": ["Run"], "type": {"executable": null}}],
                "traits": [{"name": "default", "enabledTraits": []}, {"name": "Fast", "enabledTraits": []}],
                "dependencies": [{"sourceControl": [{"identity": "log", "location": {"remote": [{"urlString": "https://example.com/log"}]}}]}, {"fileSystem": [{"path": "/log"}]}],
                "targets": [
                    {"name": "Kit", "type": "regular", "path": "Sources/Kit Files", "exclude": ["Notes"], "settings": [
                        {"tool": "swift", "kind": {"define": {"_0": "QUICK"}}, "condition": {"config": "release", "platformNames": ["macos", "linux"], "traits": ["Fast"]}},
                        {"tool": "swift", "kind": {"enableExperimentalFeature": {"_0": "AvailabilityMacro=Kit 1: macOS 15, iOS 18"}}},
                        {"tool": "swift", "kind": {"defaultIsolation": {"_0": "MainActor"}}}, {"tool": "swift", "kind": {"defaultIsolation": {"_0": "nonisolated"}}},
                        {"tool": "swift", "kind": {"interoperabilityMode": {"_0": "Cxx"}}}, {"tool": "swift", "kind": {"swiftLanguageMode": {"_0": "5"}}},
                        {"tool": "swift", "kind": {"strictMemorySafety": {}}}, {"tool": "linker", "kind": {"linkedLibrary": {"_0": "z"}}}]},
                    {"name": "Low", "type": "regular", "settings": []}, {"name": "Run", "type": "executable"}, {"name": "Kit Tests", "type": "test", "settings": []}]}
                """#
            let computed = "let package = Package(name: name, products: products) // -DSLOW"
            let manifest = try #require(Manifest(evaluated: dump, written: computed))
            #expect(manifest.name == "kit")
            #expect(manifest.traits == ["Fast"])
            #expect(manifest.tests == ["Kit Tests"])
            #expect(manifest.locations == ["log": "https://example.com/log"])
            #expect(manifest.canSet("SLOW") && !manifest.canSet("QUICK"))
            #expect(manifest.libraries.map { "\($0.product) \($0.path) \($0.dynamic) \($0.excluded)" } == ["Kit Sources/Kit Files false [\"Notes\"]", "Low Sources/Low true []"])
            #expect(
                manifest.libraries.first?.settings == [
                    #".define("QUICK", .when(platforms: [.macOS, .linux], configuration: .release))"#,
                    #".enableExperimentalFeature("AvailabilityMacro=Kit 1: macOS 15, iOS 18")"#,
                    ".defaultIsolation(MainActor.self)", ".interoperabilityMode(.Cxx)", #".swiftLanguageMode(.version("5"))"#,
                ]
            )
            #expect(Manifest(evaluated: "error: no manifest", written: computed) == nil)
            #expect(Manifest(evaluated: "{}", written: computed) == nil)
        }

        @Test
        func `a manifest that states no name, traits, tests or libraries has none`() {
            for text in ["", "let package = Package(name: name, traits: traits, targets: targets)", "let kit = Kit(name: \"kit\", traits: [\"Fast\"])"] {
                let manifest = Manifest(text)
                #expect(manifest.name == nil)
                #expect(manifest.traits.isEmpty)
                #expect(manifest.tests.isEmpty)
                #expect(manifest.libraries.isEmpty)
                #expect(manifest.supporting.isEmpty)
            }
        }

        @Test
        func `the package's name, tests and traits are read, each trait once and the default one left out`() {
            let manifest = Manifest(
                """
                let package = Package(
                    name: "kit",
                    traits: ["Fast", .trait(name: "Slow"), .trait(name: "Fast"), .other(name: "Else"), "default", "a\\(b)"],
                    targets: [.testTarget(name: "Kit Tests"), .testTarget(name: name), .target(name: "Kit")]
                )
                """
            )
            #expect(manifest.name == "kit")
            #expect(manifest.traits == ["Fast", "Slow"])
            #expect(manifest.tests == ["Kit Tests"])
        }

        @Test
        func `a dependency by address is found under its identity, one by path is not`() {
            let manifest = Manifest(
                """
                let package = Package(
                    dependencies: [
                        .package(url: "https://github.com/rule-codes/Tagged.git", branch: "main"),
                        .package(path: "../kit"),
                    ]
                )
                """
            )
            #expect(manifest.locations == ["tagged": "https://github.com/rule-codes/Tagged.git"])
        }

        @Test
        func `a library supports tests when one of its targets does, and is named once`() {
            let manifest = Manifest(
                """
                let package = Package(
                    products: [
                        .library(name: "Kit Test Support", targets: [target, "Kit Test Support"]),
                        .library(name: "Kit Test Support", targets: ["Kit Test Support"]),
                        .library(name: "Kit", targets: ["Kit"]),
                        .library(name: "Open", targets: targets),
                        .library(name: name, targets: ["Else Test Support"]),
                    ]
                )
                """
            )
            #expect(manifest.support == ["Kit Test Support"])
        }

        @Test
        func `a supporting target lies where its declaration says, or in Sources`() {
            let manifest = Manifest(
                """
                let package = Package(
                    products: [
                        .library(name: "Kit", targets: ["Kit", "Kit Test Support", "Else Test Support", "Kit Test Support", "Far Test Support"]),
                        .library(name: "Open", targets: targets),
                    ],
                    targets: [
                        .target(name: "Kit Test Support", path: "./././Tests/Support//"),
                        .target(name: "Kit Test Support", path: "Second"),
                        .target(name: "Else Test Support"),
                        .target(name: "Far Test Support", path: "/"),
                    ]
                )
                """
            )
            #expect(manifest.supporting.map(\.target) == ["Kit Test Support", "Else Test Support"])
            #expect(manifest.supporting.map { "\($0.path)" } == ["Tests/Support", "Sources/Else Test Support"])
        }

        @Test
        func `a library is read once for each target, with its folder and what it leaves out`() {
            let manifest = Manifest(
                """
                let package = Package(
                    products: [
                        .library(name: "Kit", targets: ["Kit", "Kit Core", name, "Kit Test Support"]),
                        .library(name: "Kit Core", targets: ["Kit Core"]),
                        .library(name: name, targets: ["Else"]),
                        .library(name: "Open", targets: targets),
                        .library(name: "Far", targets: ["Far"]),
                    ],
                    targets: [
                        .target(name: "Kit", path: "Source/", exclude: ["./README.md", name, "Notes/"]),
                        .target(name: "Far", path: "/"),
                    ]
                )
                """
            )
            #expect(manifest.libraries.map { "\($0.product)|\($0.target)|\($0.path)" } == ["Kit|Kit|Source", "Kit|Kit Core|Sources/Kit Core"])
            #expect(manifest.libraries.map(\.excluded) == [["README.md", "Notes"], []])
        }

        @Test
        func `the targets of the modules a product exports are libraries of that product`() {
            let manifest = Manifest(
                """
                let package = Package(
                    products: [
                        .library(name: "Kit", type: .dynamic, targets: ["Kit"]), .library(name: "Else", targets: ["Kit"]),
                    ],
                    targets: [
                        .target(name: "Kit", dependencies: [.target(name: "Kit Core")]),
                        .target(name: "Kit Core", swiftSettings: [.define("CORE")]),
                        .target(name: "Kit Test Support"),
                        .target(name: "Else"),
                        .target(name: name),
                    ]
                )
                """
            )
            let modules = ["Kit_Core", "Kit_Test_Support"]
            let dynamic = manifest.libraries(exporting: modules, of: .init(_unchecked: "Kit"))
            #expect(dynamic.map(\.target) == ["Kit Core"])
            #expect(dynamic.map { "\($0.product)" } == ["Kit"])
            #expect(dynamic.map(\.settings) == [[".define(\"CORE\")"]])
            #expect(dynamic.map(\.dynamic) == [true])
            #expect(manifest.libraries(exporting: modules, of: .init(_unchecked: "Else")).map(\.dynamic) == [false])
        }

        @Test
        func `a setting is copied when it can be written elsewhere, once`() {
            #expect(Self.settings(".define(\"A\"), .define(\"A\"), .define(\"B\", to: \"1\", .when(traits: [\"Fast\"]))") == [".define(\"A\")", ".define(\"B\", to: \"1\")"])
            #expect(
                Self.settings(".defaultIsolation(MainActor.self), .defaultIsolation(Swift.MainActor.self)")
                    == [".defaultIsolation(MainActor.self)", ".defaultIsolation(Swift.MainActor.self)"]
            )
            #expect(Self.settings(".define(name), .define(\"A\\(name)\"), .define(name()), .define(name().text)") == [])
            #expect(
                Self.settings(".define(\"A\", .when(platforms: [.linux, .macOS])), .define(\"B\", .when(platforms: [platform]))")
                    == [".define(\"A\", .when(platforms: [.linux, .macOS]))"]
            )
            #expect(Self.settings("") == [])
            #expect(Self.settings(".define(), .enableUpcomingFeature(\"MemberImportVisibility\")") == [".define()"])
        }

        @Test
        func `a test target is read with its folder, the settings of all targets, its own and the traits`() throws {
            let manifest = Manifest(
                """
                let shared: [SwiftSetting] = [.define("SHARED")]
                let package = Package(
                    name: "kit",
                    traits: ["Fast"],
                    targets: [
                        .target(name: "Kit Tests"), .testTarget(name: "Kit Tests", swiftSettings: shared + [.define("OWN"), .define("ALL")]),
                        .testTarget(name: "Far Tests", path: "./Far/"), .testTarget(name: "No Tests", path: "/"),
                    ]
                )
                for target in package.targets { target.swiftSettings = [.define("ALL")] }
                """
            )
            let tests = try #require(manifest.tested("Kit Tests", through: .init(_unchecked: "Kit")))
            #expect("\(tests.product)|\(tests.target)|\(tests.path)" == "Kit|Kit Tests|Tests/Kit Tests")
            #expect(tests.settings == [".define(\"ALL\")", ".define(\"OWN\")", ".define(\"SHARED\")", ".define(\"Fast\")"])
            #expect(manifest.tested("Far Tests", through: .init(_unchecked: "Kit")).map { "\($0.path)" } == "Far")
            #expect(manifest.tested("No Tests", through: .init(_unchecked: "Kit")) == nil)
            #expect(manifest.tested("Else Tests", through: .init(_unchecked: "Kit")) == nil)
        }

        @Test
        func `the settings of a loop over the targets come first, those of a variable of the manifest where it is named`() {
            let manifest = Manifest(
                """
                let shared: [SwiftSetting] = [.define("SHARED")]
                let unused: [SwiftSetting] = [.define("UNUSED")]
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [.target(name: "Kit", swiftSettings: shared + [.define("OWN")])]
                )
                for target in package.targets { target.swiftSettings = [.enableUpcomingFeature("ExistentialAny")] }
                for target in others { target.swiftSettings = [.define("OTHER")] }
                """
            )
            #expect(
                manifest.libraries.first?.settings == [".enableUpcomingFeature(\"ExistentialAny\")", ".define(\"OWN\")", ".define(\"SHARED\")"]
            )
        }

        @Test(arguments: [
            (condition: "isSet(\"X\")", libraries: ["Kit", "Else"]),
            (condition: "!isSet(\"X\")", libraries: ["Kit", "Extra"]),
            (condition: "ProcessInfo.processInfo.environment[\"X\"] != nil", libraries: ["Kit", "Else"]),
            (condition: "Context.environment[\"X\"] == nil", libraries: ["Kit", "Extra"]),
            (condition: "Context.environment[\"X\"] == \"1\"", libraries: ["Kit", "Else"]),
            (condition: "let given = Context.environment[\"X\"]", libraries: ["Kit", "Else"]),
            (condition: "given != nil", libraries: ["Kit", "Else"]),
            (condition: "isWanted", libraries: ["Kit", "Else"]),
            (condition: "isWanted || (true && !false)", libraries: ["Kit", "Extra"]),
            (condition: "isWanted && isLinux", libraries: ["Kit", "Else"]),
            (condition: "isWanted || isLinux", libraries: ["Kit", "Extra", "Else"]),
            (condition: "isLinux", libraries: ["Kit", "Extra", "Else"]),
            (condition: "round", libraries: ["Kit", "Extra", "Else"]),
            (condition: "nil == Context.environment[\"X\"]", libraries: ["Kit", "Extra"]),
            (condition: "\"1\" != Context.environment[\"X\"]", libraries: ["Kit", "Extra"]),
            (condition: "nil == given", libraries: ["Kit", "Extra"]),
            (condition: "Context.environment[\"X\"] == other", libraries: ["Kit", "Extra", "Else"]),
            (condition: "Context.environment[\"X\"] < \"1\"", libraries: ["Kit", "Extra", "Else"]),
            (condition: "other == nil", libraries: ["Kit", "Extra", "Else"]),
            (condition: "1 == 2", libraries: ["Kit", "Extra", "Else"]),
            (condition: "let one = other", libraries: ["Kit", "Extra", "Else"]),
            (condition: "#available(macOS 15, *)", libraries: ["Kit", "Extra", "Else"]),
            (condition: "case .some = other", libraries: ["Kit", "Extra", "Else"]),
        ])
        func `a library is read where the manifest declares it with no environment variable set`(condition: Swift.String, libraries: [Swift.String]) {
            let manifest = Manifest(
                """
                let given = ProcessInfo.processInfo.environment["GIVEN"]
                let isWanted: Bool = isSet("WANTED")
                let round = round
                let (one, two) = (1, 2)
                let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit")])
                if \(condition) {
                    package.products += [.library(name: "Extra", targets: ["Extra"])]
                    package.targets += [.target(name: "Extra")]
                } else {
                    package.products += [.library(name: "Else", targets: ["Else"])]
                    package.targets += [.target(name: "Else")]
                }
                func isSet(_ key: String) -> Bool { ProcessInfo.processInfo.environment[key] != nil }
                """
            )
            #expect(manifest.libraries.map(\.target) == libraries)
        }
    }
#endif
