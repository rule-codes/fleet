#if Command
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Testing
    import Version

    @Suite
    struct `Fleet.Composition.Taken Tests` {
        @Test
        func `every dependency of the text is read, also one a condition, a trait or the environment leaves out`() {
            let taken = Fleet.Composition.Taken.taken(
                in: """
                    var dependencies: [Package.Dependency] = [
                        .package(url: "https://github.com/a/from", from: "1.2.3"),
                        .package(url: "https://github.com/a/minor", .upToNextMinor(from: "0.1.0"), traits: ["X"]),
                        .package(url: "https://github.com/a/range", "1.0.0"..<"3.0.0"),
                        .package(url: "https://github.com/a/exact", exact: "2.0.0"),
                    ]
                    #if os(Windows)
                        dependencies.append(.package(url: "https://github.com/a/branch", branch: "main"))
                    #endif
                    if Context.environment["LOCAL"] != nil {
                        dependencies += [.package(path: "../local"), .package(name: "old", url: "https://github.com/a/old", .branch("dev"))]
                    }
                    let requirement: Package.Dependency.Requirement = .branch("main")
                    dependencies.append(.package(url: "https://github.com/a/named", requirement))
                    """
            )
            #expect(taken.map { $0.address.split(separator: "/").last.map(Swift.String.init) } == ["from", "minor", "range", "exact", "branch", "local", "old", "named"])
            #expect(taken.count { $0.isVersioned } == 4)
            #expect(taken.suffix(4).map(\.says) == [#"branch: "main""#, #"path: "../local""#, #"branch: "dev""#, "requirement"])
            #expect(taken[2].isMet(by: [Version.Semantic(major: 2, minor: 9, patch: 0)]))
            #expect(!taken[2].isMet(by: [Version.Semantic(major: 3, minor: 0, patch: 0)]))
            #expect(!taken[3].isMet(by: [Version.Semantic(major: 2, minor: 0, patch: 1)]))
        }
    }
#endif
