#if Command
    import Fleet
    import Fleet_Sweep
    import Fleet_Test_Support
    import Testing

    extension Fleet.Sweep.Renames {
        @Suite(.instance) struct Test {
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

    extension Fleet.Sweep.Renames.Test {
        @Test
        func `an address of git's own form and an older package name are renamed too, and no rename leaves the text`() {
            let former = #".package(name: "Linux", url: "git@github.com:rule-codes/linux.git", branch: "main"), .product(name: "Linux", package:"linux")"#
            let present = #".package(name: "linux-publications", url: "git@github.com:rule-codes/linux-publications.git", branch: "main"), .product(name: "Linux", package:"linux-publications")"#
            #expect(Self.renames.manifest(former) == present)
            #expect(Fleet.Sweep.Renames([:]).manifest(former) == former)
        }

        @Test
        func `of two former names that differ in capitals the first in order counts`() {
            let renames = Fleet.Sweep.Renames(["a/B": .init(owner: "a", name: "first"), "a/b": .init(owner: "a", name: "second")])
            #expect(renames.manifest(#""https://github.com/a/b""#) == #""https://github.com/a/first""#)
        }
    }
#endif
