#if Command
    import Fleet
    import Fleet_Readme
    import Testing

    @Suite struct `Fleet.Readme.Manifest Tests` {
        typealias Manifest = Fleet.Readme.Manifest

        static func manifest(_ arguments: Swift.String) -> Manifest { .init("let package = Package(name: \"p\", \(arguments))") }

        @Test func `a text without a package gives an empty manifest`() {
            #expect(Manifest("let other = Other(products: [.library(name: \"A\")])") == .init())
            #expect(Manifest("").module == nil)
        }

        @Test func `the first package of a manifest is the one read`() {
            #expect(Manifest(#"let a = Package(traits: ["A"]); let b = Package(traits: ["B"])"#).traits == ["A"])
        }

        @Test func `a default trait that names no trait enables none`() {
            let manifest = Self.manifest(#"traits: ["A", .default()]"#)
            #expect(manifest.traits == ["A"])
            #expect(manifest.enabled.isEmpty)
        }

        @Test func `a platform is written with its version, in each form a manifest can give it`() {
            let platforms = Self.manifest(#"platforms: [.macOS("27.1"), .iOS(.v18_2), .custom(name), .tvOS(.latest), .linux(), .linux]"#).platforms
            #expect(platforms == ["macOS 27.1", "iOS 18.2", "custom name", "tvOS .latest"])
        }

        @Test func `the sources of a package are those of its targets and executables, not of tests and macros`() {
            let manifest = Self.manifest(
                #"targets: [.target(name: "A"), .executableTarget(name: "B Test Support"), .testTarget(name: "C"), .macro(name: "D"), .target(name: name), other]"#
            )
            #expect(manifest.sources == ["Sources/A", "Sources/B Test Support"])
            #expect(manifest.supports.isEmpty)
        }

        @Test func `a product or trait whose name is no plain text is passed over`() {
            let manifest = Self.manifest(#"products: [.library(name: "A\(b)"), other, .library(), .plugin(name: "P")], traits: [.trait(name: name), "T", .other(name: "U"), 1]"#)
            #expect(manifest.products == [.init(name: "P", kind: "plugin")])
            #expect(manifest.traits == ["T"])
        }
    }
#endif
