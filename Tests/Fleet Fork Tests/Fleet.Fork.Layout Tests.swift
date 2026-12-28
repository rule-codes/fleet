#if Command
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
    }
#endif
