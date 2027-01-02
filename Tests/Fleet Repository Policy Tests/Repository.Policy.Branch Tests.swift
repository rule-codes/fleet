#if Command
    import Git
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Fleet_Repository_Policy
    import Fleet_Test_Support
    import Testing

    extension Fleet.Repository.Policy.Branch {
        @Suite(.instance)
        struct Test {
            @Test
            func `only a repository of rule-codes has a coordinate`() {
                #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "buffer"), in: "rule-codes")?.slug(in: "rule-codes").description == "rule-codes/buffer")
                #expect(Fleet.Repository.Coordinate(.init(owner: "coenttb", name: "bool"), in: "rule-codes") == nil)
                #expect(Fleet.Repository.Coordinate(.init(owner: "apple", name: "swift-syntax"), in: "rule-codes") == nil)
            }

            @Test
            func `findings come in the order of their documents and addresses, and an address without an owner is none`() throws {
                func dependency(_ address: Swift.String, in document: Swift.String) throws -> Package.Manifest.Dependency.Repository {
                    .init(url: try #require(Package.Manifest.Dependency.Location(address)), branch: "feature/x", document: document)
                }
                let findings = Fleet.Repository.Policy.Branch.findings(
                    in: [
                        try dependency("https://github.com/rule-forks/beta", in: "b/Package.swift"),
                        try dependency("git@github.com:Rule-Forks/gamma", in: "a/Package.swift"),
                        try dependency("https://github.com/rule-forks/alpha", in: "b/Package.swift"),
                        try dependency("https://rule-forks", in: "a/Package.swift"),
                    ],
                    organizations: ["rule-forks"]
                )

                #expect(findings.map(\.document) == ["a/Package.swift", "b/Package.swift", "b/Package.swift"])
                #expect(findings.map { $0.url.text.split(separator: "/").last } == ["gamma", "alpha", "beta"])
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
            #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "buffer"), in: "rule-codes", kind: .atom)?.kind == .atom)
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
            #expect(Fleet.Repository.Coordinate(.init(owner: "rule-codes", name: "buffer"), in: "rule-codes")?.kind == nil)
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
