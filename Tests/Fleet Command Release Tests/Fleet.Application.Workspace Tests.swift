#if Command
    import Fleet_Command_Test_Support
    import Command
    import Environment
    import File_System
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Workspace Tests` {
        static let files: [(path: Swift.String, text: Swift.String)] = [
            (
                "shop.xcworkspace/workspace.json",
                """
                {
                  "groups": [
                    {"name": "fleet", "folders": ["fleet"], "isBeside": false, "members": [], "isLinked": false},
                    {"name": "shops", "folders": [], "isBeside": true, "members": ["till/till-app", "till/none"], "isLinked": false}
                  ],
                  "omitted": [{"path": "fleet/old", "why": "archived"}, {"path": "worn", "why": "archived"}],
                  "hosts": [{"project": "till/till-app/Till.xcodeproj", "name": "Till"}],
                  "executables": [{"package": "counter", "name": "count"}],
                  "uncompiled": [{"package": "prism", "target": "Prism Dark Tests", "trait": "Dark"}],
                  "run": "Debug"
                }

                """
            ),
            (
                "counter/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "counter",
                    products: [.executable(name: "count", targets: ["Counter"])],
                    targets: [.executableTarget(name: "Counter")]
                )

                """
            ),
            (
                "derived/shop-abc/SourcePackages/checkouts/far/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "far",
                    dependencies: [.package(url: "https://example.com/fleet/lens", branch: "main", traits: ["Deep"])],
                    targets: [.target(name: "Far")]
                )

                """
            ),
            (
                "derived/shop-abc/SourcePackages/workspace-state.json",
                """
                {"object": {"dependencies": [{"packageRef": {"identity": "far"}, "subpath": "far"}, {"packageRef": {"identity": "gone"}, "subpath": "gone"}]}, "version": 7}

                """
            ),
            (
                "fleet/lens/Checks/Edge/A.swift",
                """
                #if !Edge
                @Test func a() {}
                #else
                @Test func b() {}
                #endif

                """
            ),
            (
                "fleet/lens/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "lens",
                    traits: [
                        .trait(name: "Macro"), .trait(name: "Frame", enabledTraits: ["Edge"]), .trait(name: "Edge"), .trait(name: "Deep"), .trait(name: "Wide"),
                    ],
                    targets: [
                        .target(name: "Lens"), .testTarget(name: "Lens Tests"), .testTarget(name: "Lens Macro Tests"),
                        .testTarget(name: "Lens Edge Tests", path: "Checks/Edge"), .testTarget(name: "Lens Deep Tests"), .testTarget(name: "Lens Wide Tests"),
                    ]
                )

                """
            ),
            (
                "fleet/lens/Tests/Lens Deep Tests/A.swift",
                """
                #if Deep
                @Test func a() {}
                #endif

                """
            ),
            (
                "fleet/lens/Tests/Lens Macro Tests/A.swift",
                """
                #if os(macOS) && Macro
                @Test func a() {}
                #elseif Macro || Wide
                @Test func b() {}
                #endif

                """
            ),
            (
                "fleet/lens/Tests/Lens Tests/A.swift",
                """
                #if Macro
                @Test func a() {}
                #endif
                @Test func b() {}

                """
            ),
            (
                "fleet/lens/Tests/Lens Wide Tests/A.swift",
                """
                #if (Wide)
                final class Wide { func testA() {} }
                #endif

                """
            ),
            (
                "fleet/old/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "old",
                    targets: [.target(name: "Old")]
                )

                """
            ),
            (
                "fleet/stands/prism/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "prism",
                    traits: [.default(enabledTraits: ["Color"]), .trait(name: "Color"), .trait(name: "Dark")],
                    dependencies: [
                        .package(url: "https://example.com/fleet/lens", branch: "main", traits: [
                            .trait(name: "Frame", condition: .when(traits: ["Color"])), .trait(name: "Wide", condition: .when(traits: ["Dark"])),
                        ])
                    ],
                    targets: [.target(name: "Prism"), .testTarget(name: "Prism Tests"), .testTarget(name: "Prism Dark Tests")]
                )

                """
            ),
            (
                "fleet/stands/prism/Tests/Prism Dark Tests/A.swift",
                """
                @Test func a() {}

                """
            ),
            (
                "fleet/stands/prism/Tests/Prism Tests/A.swift",
                """
                @Test func a() {}

                """
            ),
            (
                "till/till-app/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "till-app",
                    targets: [.target(name: "Till")]
                )

                """
            ),
            (
                "till/till-app/Till.xcodeproj/xcshareddata/xcschemes/Till.xcscheme",
                """
                <BuildableReference BlueprintIdentifier = "0123456789ABCDEF01234567">

                """
            ),
            (
                "worn/Package.swift",
                """
                // swift-tools-version: 6.4
                import PackageDescription
                let package = Package(
                    name: "old",
                    targets: [.target(name: "Old")]
                )

                """
            ),
        ]

        static func fixture() throws -> Swift.String {
            let root = "/tmp/rule-workspace-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            for repository in ["fleet/lens", "fleet/stands/prism", "fleet/old", "worn", "counter", "notes"] {
                try Fleet.Application.Compose.make("\(root)/\(repository)/.git")
            }
            for (path, text) in files {
                let folder = path.split(separator: "/").dropLast().joined(separator: "/")
                try Fleet.Application.Compose.make("\(root)/\(folder)")
                try Fleet.Application.Compose.write(text, at: "\(root)/\(path)")
            }
            return "\(try Fleet.Application.Rename.resolved(root))"
        }

        static func text(_ file: Swift.String) throws -> Swift.String {
            try Fleet.Composition.text(at: try Fleet.Application.Compose.path(file))
        }

        @Test func `the members and the scheme are those of the script it replaces, and a second run writes nothing`() async throws {
            let root = try Self.fixture()
            let command = Fleet.Application.Workspace(workspace: "\(root)/shop.xcworkspace", derived: "\(root)/derived")
            let folder = "\(root)/shop.xcworkspace"
            let files = ["\(folder)/contents.xcworkspacedata", "\(folder)/xcshareddata/xcschemes/shop.xcscheme"]
            #expect(try await command.written() == .init(members: 5, builds: 6, tests: 4, files: files))
            #expect(try Self.text(files[0]) == Self.contents)
            #expect(try Self.text(files[1]) == Self.scheme)
            #expect(try await command.written().files.isEmpty)
        }

        @Test func `named members alone stand in the last group, and without a resolution only their own asks count`() async throws {
            let root = try Self.fixture()
            let into = "\(root)/out.xcworkspace"
            let command = Fleet.Application.Workspace(
                workspace: "\(root)/shop.xcworkspace",
                only: ["fleet/lens"],
                derived: "\(root)/none",
                into: into
            )
            let outcome = try await command.written()
            #expect(outcome.members == 2)
            #expect(outcome.tests == 2)
            #expect(outcome.notes.count == 1)
            #expect(try Self.text("\(into)/contents.xcworkspacedata").contains("name = \"shops\">\n      <FileRef\n         location = \"group:fleet/lens\">"))
            #expect(!File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/shop.xcworkspace/contents.xcworkspacedata")))
        }

        @Test func `a resolved original asks for nothing where the workspace holds a fork of the same name`() async throws {
            func manifest(_ dependencies: Swift.String) -> Swift.String {
                "// swift-tools-version: 6.4\nimport PackageDescription\n"
                    + "let package = Package(name: \"swift-nio\", dependencies: [\(dependencies)], targets: [.target(name: \"NIO\")])\n"
            }
            func tests(fork: Swift.String) async throws -> Swift.Int {
                let root = try Self.fixture()
                let packages = "\(root)/derived/shop-abc/SourcePackages"
                try Fleet.Application.Compose.make("\(root)/fleet/\(fork)/.git")
                try Fleet.Application.Compose.write(manifest(""), at: "\(root)/fleet/\(fork)/Package.swift")
                try Fleet.Application.Compose.make("\(packages)/checkouts/swift-nio")
                try Fleet.Application.Compose.write(
                    manifest(".package(url: \"https://example.com/fleet/lens\", branch: \"main\", traits: [\"Macro\"])"),
                    at: "\(packages)/checkouts/swift-nio/Package.swift"
                )
                try Fleet.Application.Compose.write(
                    #"{"object": {"dependencies": [{"subpath": "far"}, {"subpath": "swift-nio"}]}, "version": 7}"#,
                    at: "\(packages)/workspace-state.json"
                )
                return try await Fleet.Application.Workspace(workspace: "\(root)/shop.xcworkspace", derived: "\(root)/derived").written().tests
            }
            #expect(try await tests(fork: "apple-swift-nio") == 5)
            #expect(try await tests(fork: "swift-nio") == 4)
        }

        static let contents = """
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
                     location = "group:fleet/stands/prism">
                  </FileRef>
               </Group>
               <Group
                  location = "container:"
                  name = "shops">
                  <FileRef
                     location = "group:counter">
                  </FileRef>
                  <FileRef
                     location = "group:till/till-app">
                  </FileRef>
               </Group>
               <Group
                  location = "container:"
                  name = "Hosts">
                  <FileRef
                     location = "group:till/till-app/Till.xcodeproj">
                  </FileRef>
               </Group>
            </Workspace>

            """

        static let scheme = """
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
                              BlueprintIdentifier = "Lens"
                              BuildableName = "Lens"
                              BlueprintName = "Lens"
                              ReferencedContainer = "container:fleet/lens">
                           </BuildableReference>
                     </BuildActionEntry>
                     <BuildActionEntry
                        buildForTesting = "YES"
                        buildForRunning = "YES"
                        buildForProfiling = "NO"
                        buildForArchiving = "NO"
                        buildForAnalyzing = "YES">
                           <BuildableReference
                              BuildableIdentifier = "primary"
                              BlueprintIdentifier = "Prism"
                              BuildableName = "Prism"
                              BlueprintName = "Prism"
                              ReferencedContainer = "container:fleet/stands/prism">
                           </BuildableReference>
                     </BuildActionEntry>
                     <BuildActionEntry
                        buildForTesting = "YES"
                        buildForRunning = "YES"
                        buildForProfiling = "NO"
                        buildForArchiving = "NO"
                        buildForAnalyzing = "YES">
                           <BuildableReference
                              BuildableIdentifier = "primary"
                              BlueprintIdentifier = "Counter"
                              BuildableName = "Counter"
                              BlueprintName = "Counter"
                              ReferencedContainer = "container:counter">
                           </BuildableReference>
                     </BuildActionEntry>
                     <BuildActionEntry
                        buildForTesting = "YES"
                        buildForRunning = "YES"
                        buildForProfiling = "NO"
                        buildForArchiving = "NO"
                        buildForAnalyzing = "YES">
                           <BuildableReference
                              BuildableIdentifier = "primary"
                              BlueprintIdentifier = "Till"
                              BuildableName = "Till"
                              BlueprintName = "Till"
                              ReferencedContainer = "container:till/till-app">
                           </BuildableReference>
                     </BuildActionEntry>
                     <BuildActionEntry
                        buildForTesting = "YES"
                        buildForRunning = "YES"
                        buildForProfiling = "NO"
                        buildForArchiving = "NO"
                        buildForAnalyzing = "YES">
                           <BuildableReference
                              BuildableIdentifier = "primary"
                              BlueprintIdentifier = "count"
                              BuildableName = "count"
                              BlueprintName = "count"
                              ReferencedContainer = "container:counter">
                           </BuildableReference>
                     </BuildActionEntry>
                     <BuildActionEntry
                        buildForTesting = "YES"
                        buildForRunning = "YES"
                        buildForProfiling = "NO"
                        buildForArchiving = "NO"
                        buildForAnalyzing = "YES">
                           <BuildableReference
                              BuildableIdentifier = "primary"
                              BlueprintIdentifier = "0123456789ABCDEF01234567"
                              BuildableName = "Till.app"
                              BlueprintName = "Till"
                              ReferencedContainer = "container:till/till-app/Till.xcodeproj">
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
                     <TestableReference
                        skipped = "NO"
                        parallelizable = "NO">
                        <BuildableReference
                           BuildableIdentifier = "primary"
                           BlueprintIdentifier = "Lens Edge Tests"
                           BuildableName = "Lens Edge Tests"
                           BlueprintName = "Lens Edge Tests"
                           ReferencedContainer = "container:fleet/lens">
                        </BuildableReference>
                     </TestableReference>
                     <TestableReference
                        skipped = "NO"
                        parallelizable = "NO">
                        <BuildableReference
                           BuildableIdentifier = "primary"
                           BlueprintIdentifier = "Lens Deep Tests"
                           BuildableName = "Lens Deep Tests"
                           BlueprintName = "Lens Deep Tests"
                           ReferencedContainer = "container:fleet/lens">
                        </BuildableReference>
                     </TestableReference>
                     <TestableReference
                        skipped = "NO"
                        parallelizable = "NO">
                        <BuildableReference
                           BuildableIdentifier = "primary"
                           BlueprintIdentifier = "Prism Tests"
                           BuildableName = "Prism Tests"
                           BlueprintName = "Prism Tests"
                           ReferencedContainer = "container:fleet/stands/prism">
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

        #if !os(Windows)
            private static func run(_ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                try await Fleet.Application.Stage().run(["workspace"] + options, exit: code)
            }

            @Test(.hang)
            func `the command names each file it wrote and what it could not read, and looks for Xcode's data in the home folder`() async throws {
                let root = try Self.fixture()
                defer { Fleet.Application.Sweep.remove(root) }
                let folder = "\(root)/shop.xcworkspace"
                let packages = "\(root)/derived/shop-abc/SourcePackages"
                try Fleet.Application.Compose.make("\(packages)/checkouts/broken")
                try Fleet.Application.Compose.write("no manifest\n", at: "\(packages)/checkouts/broken/Package.swift")
                try Fleet.Application.Compose.write(
                    #"{"object": {"dependencies": [{"subpath": "far"}, {"subpath": "broken"}, {"identity": "none"}]}}"#,
                    at: "\(packages)/workspace-state.json"
                )
                let first = try await Self.run(folder, "--derived-data", "\(root)/derived")
                #expect(
                    first.out == "5 members, 6 build entries, 4 test targets\nwritten: \(folder)/contents.xcworkspacedata\n"
                        + "written: \(folder)/xcshareddata/xcschemes/shop.xcscheme\n"
                )
                #expect(first.err.hasPrefix("rule codes workspace: its asks for traits are not read: "))
                let home = try await Fleet.Application.Stage().run("workspace", folder, environment: ["HOME": root])
                #expect(home.err == "rule codes workspace: no resolution of shop in \(root)/Library/Developer/Xcode/DerivedData: only the members' asks for traits are read\n")
            }

            @Test(.hang)
            func `a folder that is no workspace, or a member that cannot be read, ends with the status 2`() async throws {
                let root = try Self.fixture()
                defer { Fleet.Application.Sweep.remove(root) }
                #expect(try await Self.run("\(root)/fleet", exit: 2).err.contains("\(root)/fleet is not an .xcworkspace folder"))
                try Fleet.Application.Compose.write("no manifest\n", at: "\(root)/counter/Package.swift")
                #expect(try await Self.run("\(root)/shop.xcworkspace", exit: 2).err.hasPrefix("rule codes workspace: "))
            }

            @Test(.hang)
            func `without a home folder and a folder for temporary files, the root and /tmp take their place`() async throws {
                let root = try Self.fixture()
                defer { Fleet.Application.Sweep.remove(root) }
                await #expect(processExitsWith: .success) { [root = root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Environment.write.unset("HOME")
                        try Environment.write.unset("TMPDIR")
                        let outcome = try await Fleet.Application.Workspace(workspace: "\(root)/shop.xcworkspace").written()
                        #expect(outcome.members == 5)
                        #expect(outcome.notes == ["no resolution of shop in /Library/Developer/Xcode/DerivedData: only the members' asks for traits are read"])
                    }
                }
            }

            @Test
            func `the members, the folder of Xcode's data and the folder to write into are read`() throws {
                let options = ["w", "--member", "a", "--member", "b", "--derived-data", "d", "--into", "i"]
                let command = try Command.parse(Fleet.Application.Workspace.self, from: options, initial: .init())
                #expect(command.only == ["a", "b"])
                #expect([command.workspace, command.derived, command.into] == ["w", "d", "i"])
            }

            @Test
            func `every resolution of the workspace is read, one of another workspace is not, and one that is not JSON is refused`() throws {
                let stage = try Fleet.Application.Stage()
                func state(_ folder: Swift.String, _ name: Swift.String) throws {
                    try stage.write(#"{"object": {"dependencies": [{"subpath": "\#(name)"}, {"subpath": "gone"}, {"identity": "x"}]}}"#, to: "\(folder)/SourcePackages/workspace-state.json")
                    try stage.write("", to: "\(folder)/SourcePackages/checkouts/\(name)/Package.swift")
                }
                #expect(try Fleet.Application.Workspace.resolved("shop", in: "\(stage.root)/none") == nil)
                try stage.write("", to: "shop-0/Info.plist")
                #expect(try Fleet.Application.Workspace.resolved("shop", in: stage.root) == nil)
                try state("shop-1", "a")
                try state("shop-2", "b")
                try state("shopping-1", "c")
                try stage.write("{}", to: "shop-4/SourcePackages/workspace-state.json")
                #expect(
                    try Fleet.Application.Workspace.resolved("shop", in: stage.root)
                        == ["\(stage.root)/shop-1/SourcePackages/checkouts/a", "\(stage.root)/shop-2/SourcePackages/checkouts/b"]
                )
                try stage.write("no json", to: "shop-3/SourcePackages/workspace-state.json")
                #expect {
                    try Fleet.Application.Workspace.resolved("shop", in: stage.root)
                } throws: {
                    "\($0)".contains("shop-3/SourcePackages/workspace-state.json is not JSON: ")
                }
            }
        #endif
    }
#endif
