#if Command
    import File_System
    package import Fleet
    package import Fleet_Composition
    import Package_Manager
    package import Package_Manager_Model

    import Fleet_Command

    extension Fleet.Application.Compose {
        package static func member(
            _ name: Package.Name,
            depending names: [Swift.String] = []
        )
            -> Fleet.Composition.Member
        {
            .init(
                name: name,
                checkout: File.Directory("/checkouts/\(name)"),
                entries: ["Package.swift", "Sources"],
                manifest: .init(
                    name: "\(name)",
                    toolsVersion: .init(major: 6, minor: 4, patch: 0),
                    dependencies: names.map {
                        .init(source: .fileSystem(identity: .init($0), path: "/checkouts/\($0)"))
                    },
                    targets: [.init(name: .init(_unchecked: "\(name) target"), kind: .regular)]
                )
            )
        }
    }
#endif
