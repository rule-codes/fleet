#if Command
    import JSON
    import Fleet
    import Fleet_Fork
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Fork.Eval.Swap Tests` {
        typealias Swap = Fleet.Fork.Eval.Swap

        static let manifest = """
            import PackageDescription

            let package = Package(name: "benchmarks", dependencies: [.package(name: "m", path: "../"), .package(url: "https://github.com/o/n.git", from: "1.0.0")])
            """

        static let system = Swap(original: "https://github.com/apple/swift-system.git", fork: "https://github.com/rule-forks/swift-system")

        @Test
        func `the forks a manifest takes are those of rule-forks, without .git`() {
            let manifest = """
                let package = Package(name: "m")
                package.dependencies += [
                    .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
                    .package(url: "https://github.com/rule-forks/swift-system.git", branch: "main"),
                    .package(url: "https://github.com/rule-forks/swift-atomics", branch: "main"),
                ]
                """
            #expect(Swap.forks(in: manifest) == ["rule-forks/swift-system", "rule-forks/swift-atomics"])
        }

        @Test
        func `every fork that the resolved graph takes is mirrored, not one the manifest alone names`() throws {
            let resolved = try JSON.parse(
                """
                {"pins": [
                    {"identity": "swift-system", "location": "https://github.com/rule-forks/swift-system.git"},
                    {"identity": "kernel", "location": "https://github.com/rule-codes/kernel"},
                    {"identity": "local", "location": "/tmp/local"}
                ], "version": 3}
                """
            )
            let upstreams = [
                "rule-forks/swift-system": "https://github.com/apple/swift-system.git",
                "rule-forks/swift-atomics": "https://github.com/apple/swift-atomics",
            ]
            #expect(Swap.taken(by: resolved) { upstreams[$0] } == [Self.system])
        }

        @Test
        func `each original is mirrored to its fork, with .git and without`() {
            let pins = Swap.mirrors([Self.system])["object"].array ?? []
            #expect(
                pins.map { Swift.String($0["original"]) } == ["https://github.com/apple/swift-system", "https://github.com/apple/swift-system.git"]
            )
            #expect(pins.map { Swift.String($0["mirror"]) } == [Self.system.fork, Self.system.fork])
        }

        @Test
        func `a manifest names each fork by branch, once`() {
            let swapped = Swap.swapped(Self.manifest, [Self.system])
            #expect(swapped.hasPrefix(Self.manifest))
            #expect(swapped.contains(".package(url: \"https://github.com/rule-forks/swift-system\", branch: \"main\"),"))
            #expect(Swap.swapped(swapped, [Self.system]) == swapped)
        }

        @Test
        func `a package that the manifest names at its original is left to the mirror`() {
            let named = Swap(original: "https://github.com/o/n", fork: "https://github.com/rule-forks/o-n")
            #expect(Swap.swapped(Self.manifest, [named]) == Self.manifest)
            #expect(Swap.swapped(Self.manifest, []) == Self.manifest)
        }
    }
#endif
