#if Command
    import File_System
    import Fleet
    import Package_Manager
    import Package_Manager_Model
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Workspace Tests` {
        typealias Workspace = Fleet.Composition.Workspace

        static let settings = """
            {"groups": [
            {"name": "fleet", "folders": ["fleet"], "isBeside": false, "members": [], "isLinked": false},
            {"name": "shops", "folders": [], "isBeside": true, "members": ["till/app", "till/none"], "isLinked": true}],
            "omitted": [{"path": "fleet/old", "why": "archived"}, {"path": "worn", "why": "archived"}],
            "hosts": [{"project": "till/Till.xcodeproj", "name": "Till"}], "executables": [{"package": "fleet/lens", "name": "polish"}],
            "uncompiled": [{"package": "lens", "target": "Dark Tests", "trait": "Dark"}], "run": "Release"}
            """

        static let scheme = "till/Till.xcodeproj/xcshareddata/xcschemes/Till.xcscheme"

        static let files = [
            "settings.json": settings, scheme: #"BlueprintIdentifier = "0123" BlueprintIdentifier = "0123456789ABCDEF01234567""#,
            "fleet/lens/.git": "", "fleet/lens/Package.swift": "", "fleet/.hidden/prism/.git": "", "fleet/.hidden/prism/Package.swift": "",
            "fleet/deep/Alpha/.git": "", "fleet/deep/Alpha/Package.swift": "", "fleet/old/.git": "", "fleet/old/Package.swift": "", "fleet/bare/.git": "",
            "worn/.git": "", "worn/Package.swift": "", "counter/.git": "", "counter/Package.swift": "", "loose/Package.swift": "", "till/app/Package.swift": "",
        ]

        static func settings(at root: Swift.String) throws -> Workspace.Settings { try .init(at: File.Path("\(root)/settings.json")) }

        @Test func `a group holds the repositories below its folders by name, those beside it and its own members, where each is a package`() throws {
            try Fixture.folder(Self.files) { root in
                let groups = try Workspace.Group.groups(try Self.settings(at: root), only: [], root: root)
                #expect(
                    groups == [
                        .init(name: "fleet", locations: ["fleet/deep/Alpha", "fleet/lens"]), .init(name: "shops", locations: ["counter", "till/app"]),
                    ]
                )
            }
        }

        @Test func `the repositories of a group stand by the name of their folder, in small letters, and not by the path to it`() throws {
            let files = Self.files.merging(["fleet/aft/Zoom/.git": "", "fleet/aft/Zoom/Package.swift": "", "fleet/z/bell/.git": "", "fleet/z/bell/Package.swift": ""]) { $1 }
            try Fixture.folder(files) { root in
                let groups = try Workspace.Group.groups(try Self.settings(at: root), only: [], root: root)
                #expect(groups.first?.locations == ["fleet/deep/Alpha", "fleet/z/bell", "fleet/lens", "fleet/aft/Zoom"])
            }
        }

        @Test func `asked for some members, the last group holds those alone`() throws {
            try Fixture.folder(Self.files) { root in
                let groups = try Workspace.Group.groups(try Self.settings(at: root), only: ["fleet/old", "gone"], root: root)
                #expect(groups == [.init(name: "shops", locations: ["fleet/old"])])
            }
        }

        @Test func `settings that are none, and a folder that is not there, are refused`() throws {
            try Fixture.folder(["settings.json": "{}", "other.json": Self.settings]) { root in
                #expect {
                    try Self.settings(at: root)
                } throws: {
                    "\($0)".contains("\(root)/settings.json does not hold a workspace's settings: ")
                }
                let settings = try Workspace.Settings(at: File.Path("\(root)/other.json"))
                #expect {
                    try Workspace.Group.groups(settings, only: [], root: root)
                } throws: {
                    "\($0)".contains("cannot list \(root)/fleet: ")
                }
            }
        }

        static func lens(
            at root: Swift.String,
            _ tests: [Package.Target.Name] = [],
            traits: [Package.Manifest.Trait] = [],
            kinds: [Package.Manifest.Target.Kind] = []
        ) throws -> Fleet.Composition.Member {
            try Fixture.member(
                "lens",
                at: "\(root)/fleet/lens",
                .init(
                    name: "lens",
                    toolsVersion: Fixture.tools,
                    products: [.init(name: "grind", kind: .executable, targets: ["Lens"]), .init(name: "Lens", kind: .library(.automatic), targets: ["Lens"])],
                    targets: [.init(name: "Lens", kind: .regular)] + kinds.map { .init(name: .init(_unchecked: "\($0)"), kind: $0) }
                        + tests.map { .init(name: $0, kind: .test) },
                    traits: traits
                )
            )
        }

        @Test func `a workspace builds each library, program and host, and runs each test its settings do not leave out`() throws {
            try Fixture.folder(Self.files) { root in
                let lens = try Self.lens(at: root, ["Lens Tests", "Dark Tests"], kinds: [.executable, .macro, .plugin])
                func workspace(_ group: Swift.String) throws -> Workspace {
                    let groups = [Workspace.Group(name: group, locations: ["fleet/lens", "fleet/unread"])]
                    return try .init(try Self.settings(at: root), groups: groups, members: ["fleet/lens": lens], fetched: [], root: root)
                }
                let shop = try workspace("shops")
                #expect(shop.groups.map(\.name) == ["shops", "Hosts"])
                #expect(shop.groups.last?.locations == ["till/Till.xcodeproj"])
                #expect(shop.run == "Release")
                #expect(shop.tests == [.init(name: "Lens Tests", container: "fleet/lens")])
                let host = Workspace.Reference(name: "Till", container: "till/Till.xcodeproj", identifier: "0123456789ABCDEF01234567", product: "Till.app")
                #expect(shop.builds == ["Lens", "executable", "grind", "polish"].map { .init(name: $0, container: "fleet/lens") } + [host])
                #expect(try workspace("fleet").builds.map(\.name) == ["Lens", "executable", "polish", "Till"])
            }
        }

        @Test func `a host whose scheme names no target is refused`() throws {
            try Fixture.folder(Self.files.merging([Self.scheme: #"BlueprintIdentifier = "0123456789ABCDEF012345678""#]) { $1 }) { root in
                #expect(throws: Fleet.Error.configuration("\(root)/\(Self.scheme) names no target by its identifier")) {
                    try Workspace(try Self.settings(at: root), groups: [], members: [:], fetched: [], root: root)
                }
            }
        }

        static func ask(_ trait: Swift.String, when condition: Swift.Set<Swift.String>? = nil, from name: Package.Name = "user") throws -> Fleet.Composition.Member {
            let traits = [Package.Dependency.Evaluation.Trait(name: trait, condition: condition.map { .init(traits: $0) })]
            return try Fixture.member(
                name,
                at: "/checkouts/\(name)",
                .init(
                    name: name,
                    toolsVersion: Fixture.tools,
                    dependencies: [.init(source: .fileSystem(identity: "Lens", path: "/checkouts/lens"), traits: traits)],
                    targets: [.init(name: "User", kind: .regular)],
                    traits: [.init(name: "default", enabledTraits: ["On"]), .init(name: "On", enabledTraits: []), .init(name: "Off")]
                )
            )
        }

        @Test func `a trait is on where a member asks for it, or for one that turns it on, and its condition holds`() throws {
            let lens = try Self.lens(
                at: "/checkouts",
                traits: [.init(name: "default", enabledTraits: ["Base"]), .init(name: "Base"), .init(name: "Wide", enabledTraits: ["Edge"]), .init(name: "Edge")]
            )
            func on(_ members: Fleet.Composition.Member...) -> Swift.Set<Swift.String>? { Workspace.Demand.met(by: members + [lens])["lens"] }
            #expect(on() == ["default", "Base"])
            #expect(on(try Self.ask("Wide")) == ["default", "Base", "Wide", "Edge"])
            #expect(on(try Self.ask("Wide", when: ["On"])) == ["default", "Base", "Wide", "Edge"])
            #expect(on(try Self.ask("Wide", when: ["Off"])) == ["default", "Base"])
        }

        @Test func `a trait that another member's trait asks for turns on what waits for it`() throws {
            let lens = try Self.lens(at: "/checkouts", traits: [.init(name: "Wide")])
            var chained = try Self.ask("Wide", when: ["Late"], from: "chained")
            chained.manifest = .init(
                name: "chained",
                toolsVersion: Fixture.tools,
                dependencies: chained.manifest.dependencies,
                traits: [.init(name: "Late")]
            )
            var asking = try Self.ask("Late", from: "asking")
            asking.manifest = .init(
                name: "asking",
                toolsVersion: Fixture.tools,
                dependencies: [.init(source: .fileSystem(identity: "chained", path: "/checkouts/chained"), traits: [.init(name: "Late")])]
            )
            #expect(Workspace.Demand.met(by: [chained, asking, lens])["lens"] == ["default", "Wide"])
            #expect(Workspace.Demand.met(by: [chained, lens])["lens"] == ["default"])
        }

        static func isShut(_ files: Swift.String..., on: Swift.Set<Swift.String> = ["On"]) throws -> Swift.Bool {
            var isShut = false
            let named = Swift.Dictionary(uniqueKeysWithValues: files.enumerated().map { ("Tests/\($0).swift", $1) })
            try Fixture.folder(named.merging(["Tests/note.txt": "@Test func open() {}"]) { $1 }) { root in
                isShut = try Workspace.Gate(declared: ["On", "Off"], on: on).isShut(File.Directory(File.Path("\(root)/Tests")))
            }
            return isShut
        }

        @Test(arguments: [
            ("Off", true), ("On", false), ("!On", true), ("!Off", false), ("(Off)", true), ("DEBUG", false), ("Off && DEBUG", true), ("DEBUG && Off", true), ("On && DEBUG", false),
            ("Off || DEBUG", false), ("Off || Off", true), ("Off || On", false), ("On && !Off", false), ("On && On && Off", true), ("os(Linux)", false), ("DEBUG || On && Off", false),
            ("On && Off || Off", true), ("-Off", false), ("On == Off", false),
        ])
        func `a test under a condition that the traits decide is shut where they decide against it`(condition: Swift.String, shut: Swift.Bool) throws {
            #expect(try Self.isShut("#if \(condition)\n@Test func a() {}\n#endif\n") == shut)
        }

        @Test func `the branch that a trait takes shuts the later ones, and the code around a condition stays as it is`() throws {
            #expect(try Self.isShut("#if On\nlet a = 1\n#elseif DEBUG\n@Test func a() {}\n#else\n@Test func b() {}\n#endif\n"))
            #expect(try !Self.isShut("#if Off\nlet a = 1\n#else\n@Test func b() {}\n#endif\n"))
            #expect(try Self.isShut("#if Off\n#if On\n@Test func a() {}\n#endif\n#endif\n"))
            #expect(try !Self.isShut("#if Off\n@Test func a() {}\n#endif\n@Test func b() {}\n"))
            #expect(try Self.isShut("#if Off\n#endif\n#if Off\nfinal class T { func testA() {}; func test_a() {}; func helper() {} }\n#endif\n"))
        }

        @Test func `a target is shut only where every file is, where it holds a test, and where a trait is off`() throws {
            let shut = "#if Off\n@Test func a() {}\n#endif\n"
            #expect(try Self.isShut(shut, shut))
            #expect(try !Self.isShut(shut, "@Test func b() {}"))
            #expect(try !Self.isShut("func helper() {}\nfunc testing() {}"))
            #expect(try !Self.isShut("#if Other\n@Test func a() {}\n#endif", on: ["On", "Off"]))
            #expect(try !Workspace.Gate(declared: ["Off"], on: []).isShut(File.Directory(File.Path("/none"))))
        }

        @Test func `a test target that no trait of the workspace opens is not run`() throws {
            try Fixture.folder(Self.files.merging(["fleet/lens/Tests/Wide Tests/A.swift": "#if Wide\n@Test func a() {}\n#endif\n"]) { $1 }) { root in
                let lens = try Self.lens(at: root, ["Wide Tests"], traits: [.init(name: "Wide")])
                func tests(_ fetched: [Fleet.Composition.Member]) throws -> [Swift.String] {
                    let groups = [Workspace.Group(name: "fleet", locations: ["fleet/lens"])]
                    return try Workspace(try Self.settings(at: root), groups: groups, members: ["fleet/lens": lens], fetched: fetched, root: root).tests.map(\.name)
                }
                #expect(try tests([]).isEmpty)
                #expect(try tests([try Self.ask("Wide")]) == ["Wide Tests"])
                #expect(try tests([try Self.ask("Wide", from: "lens")]).isEmpty)
            }
        }

        static let workspace = Workspace(
            groups: [.init(name: "fleet", locations: ["fleet/lens", "fleet/prism"]), .init(name: "Hosts", locations: [])],
            builds: [.init(name: "Till", container: "Till.xcodeproj", identifier: "01", product: "Till.app")],
            tests: [.init(name: "Lens Tests", container: "fleet/lens")],
            run: "Debug"
        )

        @Test func `the contents of a workspace name each group and the place of each of its members`() {
            #expect(
                Self.workspace.contents == """
                    <?xml version="1.0" encoding="UTF-8"?>
                    <Workspace
                       version = "1.0">
                       <Group
                          location = "container:"
                          name = "fleet">
                          <FileRef
                             location = "group:fleet/lens">
                          </FileRef>
                          <FileRef
                             location = "group:fleet/prism">
                          </FileRef>
                       </Group>
                       <Group
                          location = "container:"
                          name = "Hosts">
                       </Group>
                    </Workspace>

                    """
            )
        }

        @Test func `the scheme of a workspace names what it builds, what it tests and how it runs`() {
            #expect(
                Self.workspace.scheme == """
                    <?xml version="1.0" encoding="UTF-8"?>
                    <Scheme
                       LastUpgradeVersion = "2710"
                       version = "1.3">
                       <BuildAction
                          parallelizeBuildables = "YES"
                          buildImplicitDependencies = "YES">
                          <BuildActionEntries>
                             <BuildActionEntry
                                buildForTesting = "YES"
                                buildForRunning = "YES"
                                buildForProfiling = "NO"
                                buildForArchiving = "NO"
                                buildForAnalyzing = "YES">
                                   <BuildableReference
                                      BuildableIdentifier = "primary"
                                      BlueprintIdentifier = "01"
                                      BuildableName = "Till.app"
                                      BlueprintName = "Till"
                                      ReferencedContainer = "container:Till.xcodeproj">
                                   </BuildableReference>
                             </BuildActionEntry>
                          </BuildActionEntries>
                       </BuildAction>
                       <TestAction
                          buildConfiguration = "Debug"
                          selectedDebuggerIdentifier = ""
                          selectedLauncherIdentifier = "Xcode.IDEFoundation.Launcher.PosixSpawn"
                          shouldUseLaunchSchemeArgsEnv = "NO">
                          <Testables>
                             <TestableReference
                                skipped = "NO"
                                parallelizable = "NO">
                                <BuildableReference
                                   BuildableIdentifier = "primary"
                                   BlueprintIdentifier = "Lens Tests"
                                   BuildableName = "Lens Tests"
                                   BlueprintName = "Lens Tests"
                                   ReferencedContainer = "container:fleet/lens">
                                </BuildableReference>
                             </TestableReference>
                          </Testables>
                       </TestAction>
                       <LaunchAction
                          buildConfiguration = "Debug"
                          selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
                          selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
                          launchStyle = "0"
                          useCustomWorkingDirectory = "NO"
                          ignoresPersistentStateOnLaunch = "NO"
                          debugDocumentVersioning = "YES"
                          debugServiceExtension = "internal"
                          allowLocationSimulation = "YES">
                       </LaunchAction>
                       <ProfileAction
                          buildConfiguration = "Release"
                          shouldUseLaunchSchemeArgsEnv = "YES"
                          savedToolIdentifier = ""
                          useCustomWorkingDirectory = "NO"
                          debugDocumentVersioning = "YES">
                       </ProfileAction>
                       <AnalyzeAction
                          buildConfiguration = "Debug">
                       </AnalyzeAction>
                       <ArchiveAction
                          buildConfiguration = "Release"
                          revealArchiveInOrganizer = "YES">
                       </ArchiveAction>
                    </Scheme>

                    """
            )
        }
    }
#endif
