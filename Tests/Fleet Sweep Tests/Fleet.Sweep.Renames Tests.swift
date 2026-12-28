#if Command
    import Fleet
    import Fleet_Sweep
    import Testing

    extension Fleet.Sweep.Renames {
        @Suite struct Test {
            static let renames = Fleet.Sweep.Renames(["rule-codes/linux": .init(owner: "rule-codes", name: "linux-publications")])

            @Test
            func `a manifest that takes a repository by its former name takes it by its present one`() {
                let former = """
                    dependencies: [
                        .package(url: "https://github.com/rule-codes/linux", branch: "main"),
                        .package(url: "https://github.com/rule-codes/linux-kernel.git", branch: "main"),
                    ],
                    targets: [.target(name: "linux", dependencies: [.product(name: "Linux", package: "linux"), .product(name: "Kernel", package: "linux-kernel")])]
                    """
                let present = """
                    dependencies: [
                        .package(url: "https://github.com/rule-codes/linux-publications", branch: "main"),
                        .package(url: "https://github.com/rule-codes/linux-kernel.git", branch: "main"),
                    ],
                    targets: [.target(name: "linux", dependencies: [.product(name: "Linux", package: "linux-publications"), .product(name: "Kernel", package: "linux-kernel")])]
                    """
                #expect(Self.renames.manifest(former) == present)
                #expect(Self.renames.manifest(present) == present)
            }

            @Test
            func `a package of another owner keeps its name`() {
                let manifest = #".package(url: "https://github.com/apple/linux.git", from: "1.0.0")], .product(name: "Linux", package: "linux")"#
                #expect(Self.renames.manifest(manifest) == manifest)
            }
        }
    }
#endif
