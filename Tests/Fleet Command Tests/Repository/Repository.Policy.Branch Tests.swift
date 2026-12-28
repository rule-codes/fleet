#if Command
    import Byte
    import Git
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Fleet_Command
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy.Branch {
        @Suite
        struct Test {
            @Test
            func `only a repository of rule-codes has a coordinate`() {
                #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "buffer"))?.description == "rule-codes/buffer")
                #expect(Fleet.Repository.Coordinate(.init(owner: "coenttb", name: "bool")) == nil)
                #expect(Fleet.Repository.Coordinate(.init(owner: "apple", name: "swift-syntax")) == nil)
            }

            @Test
            func `only non-main Rule branches refuse`() {
                let dependencies: [Package.Manifest.Dependency.Repository] = [
                    .init(
                        url: Package.Manifest.Dependency.Location("https://github.com/rule-forks/alpha")!,
                        branch: "feature/x",
                        document: "Package.swift"
                    ),
                    .init(
                        url: Package.Manifest.Dependency.Location("https://github.com/rule-forks/beta")!,
                        branch: "main",
                        document: "Package.swift"
                    ),
                    .init(
                        url: Package.Manifest.Dependency.Location("https://github.com/elsewhere/swift-gamma.git")!,
                        branch: "feature/x",
                        document: "Package.swift"
                    ),
                ]

                let findings = Fleet.Repository.Policy.Branch.findings(
                    in: dependencies,
                    organizations: ["rule-forks"]
                )

                #expect(
                    findings == [
                        .init(
                            document: "Package.swift",
                            url: Package.Manifest.Dependency.Location("https://github.com/rule-forks/alpha")!,
                            branch: "feature/x"
                        )
                    ]
                )
            }
        }
    }

    extension Fleet.Repository.Policy.Branch.Test {
        @Test
        func `a repository lints under the kind it states, in any organization`() {
            #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "buffer"), kind: .atom)?.kind == .atom)
            #expect(Fleet.Repository.Coordinate.bundle(kind: "standard") == "rule")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "atom") == "rule")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "extensions") == "rule")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "fork") == "rule")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "composition") == "rule")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "product") == "product")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "instance") == "product")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "host") == "product")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "house") == "product")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "film") == "product")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "statute-composition") == "product")
        }

        @Test
        func `a repository that states no library kind has none`() {
            #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "buffer"))?.kind == nil)
            #expect(Fleet.Repository.Coordinate.bundle(kind: "") == "rule")
            #expect(Fleet.Repository.Coordinate.bundle(kind: "control") == "rule")
        }

        @Test
        func `every kind reads back from its name`() {
            for kind in Fleet.Kind.allCases {
                #expect(Fleet.Kind(name: kind.name) == kind)
            }
            #expect(Fleet.Kind(name: "fork") == nil)
            #expect(Fleet.Kind(name: "") == nil)
        }
    }
#endif
