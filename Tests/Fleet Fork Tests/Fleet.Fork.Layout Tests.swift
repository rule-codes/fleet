#if Command
    import File_System
    import Fleet_Composition
    import Git
    import Package_Manager_Model
    import Path
    import Fleet
    import Testing

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.Layout Tests` {
        static let layout = Fleet.Fork.Layout(
            targets: [
                .init(folder: nil, manifest: .init(name: "Root", kind: .regular)),
                .init(folder: "Kit/Code", manifest: .init(name: "Kit", kind: .regular, exclude: ["Out"])),
                .init(folder: "Kit/Code/Checks", manifest: .init(name: "Checks", kind: .test)),
                .init(folder: "Tool", manifest: .init(name: "Tool", kind: .executable, sources: ["In", "One.swift"])),
                .init(folder: "Plugins/P", manifest: .init(name: "P", kind: .plugin)),
            ]
        )

        @Test(arguments: ["A.swift", "Kit/Code/A.swift", "Kit/B.swift", "Tool/In/A.swift", "Tool/One.swift", "Kit/Code/Outer.swift"] as [Git.Path])
        func `a target that is no test and no plugin is read`(path: Git.Path) {
            #expect(Self.layout.reads(path))
        }

        @Test(
            arguments: [
                "Package.swift", ".build/checkouts/a/A.swift", "Kit/Code/Out/A.swift", "Kit/Code/Checks/A.swift", "Tool/Two.swift",
                "Plugins/P/A.swift",
            ] as [Git.Path]
        )
        func `what no such target builds is not read`(path: Git.Path) {
            #expect(!Self.layout.reads(path))
        }

        @Test func `the folders name each target that is read`() {
            #expect(Self.layout.folders == ["": "Root", "Kit/Code": "Kit", "Tool": "Tool"])
        }

        @Test func `a target's own folder is not among its files, and one left out by an empty path leaves out all`() {
            #expect(!Self.layout.reads("Tool"))
            #expect(Self.layout.reads("Kit/Code"))
            let none = Fleet.Fork.Layout(targets: [.init(folder: "Kit", manifest: .init(name: "Kit", kind: .regular, exclude: ["."]))])
            #expect(!none.reads("Kit/A.swift"))
            #expect(!none.reads("Other/A.swift"))
        }

        @Test func `of two targets in one folder the first names it`() {
            let targets = ["A", "B"].map { Fleet.Fork.Layout.Target(folder: "Kit", manifest: .init(name: .init(_unchecked: $0), kind: .regular)) }
            #expect(Fleet.Fork.Layout(targets: targets).folders == ["Kit": "A"])
        }

        @Test func `a target's folder is the one it states, else the one of its name, else the root that holds the sources`() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-layout-test", key: "", suffix: "")
            let checkout = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-layout-test-"))
            defer { try? checkout.delete.recursive() }
            try File.Directory(File.Path("\(checkout.path)/Source/Named")).create.recursive()
            let targets: [Package.Manifest.Target] = [
                .init(name: "Named", kind: .regular), .init(name: "Loose", kind: .regular), .init(name: "Stated", kind: .regular, path: "./Code/"),
            ]
            let member = Fleet.Composition.Member(
                name: "kit",
                checkout: checkout,
                entries: [],
                manifest: .init(name: "kit", toolsVersion: .init(major: 6, minor: 0), targets: targets)
            )
            #expect(Fleet.Fork.Layout(of: member).targets.map(\.folder) == ["Source/Named", "Source", "Code"])
            let bare = Fleet.Fork.Layout(of: [.init(name: "No\u{0}Path", kind: .regular), .init(name: "Lost", kind: .regular)], at: File.Directory("/none"))
            #expect(bare.targets.last?.folder == "Sources/Lost")
        }
    }
#endif
