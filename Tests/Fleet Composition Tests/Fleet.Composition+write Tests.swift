#if Command
    import File_System
    import Fleet
    import Package_Manager
    import Package_Manager_Model
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition+write Tests` {
        static let note = "\(Fleet.Composition.mark)\n// The sources are in the products this target depends on.\n"

        static func write(_ members: [Fleet.Composition.Member], into folder: Swift.String) throws {
            try Fleet.Composition(members).write(into: File.Directory(File.Path(folder)))
        }

        static func optics(at root: Swift.String) throws -> Fleet.Composition.Member {
            try Fixture.member(
                "optics",
                at: "\(root)/optics",
                entries: ["Package.swift", "Sources", "Macros"],
                .init(
                    name: "optics",
                    toolsVersion: Fixture.tools,
                    products: [.init(name: "Interposed", kind: .library(.dynamic), targets: ["Lens"])],
                    targets: [
                        .init(name: "Lens", kind: .regular), .init(name: "Lens Macro", kind: .macro, path: "Macros/Lens"),
                        .init(name: "Lens Tests", kind: .test, dependencies: [.target(name: "Lens Macro")]),
                    ]
                )
            )
        }

        static let files = ["optics/Package.swift": "// swift-tools-version: 6.4\n", "optics/Sources/Lens/Lens.swift": "", "optics/Macros/Lens/Macro.swift": "macro"]

        @Test func `a composition writes the source of its own target, the program for its libraries and a link to each twin's folder`() throws {
            try Fixture.folder(Self.files) { root in
                try Self.write([try Self.optics(at: root)], into: "\(root)/fleet")
                #expect(try Fixture.text("\(root)/fleet/Sources/Composed Sources/Composed Sources.swift") == Self.note)
                #expect(try Fixture.text("\(root)/fleet/Sources/Composed Libraries/main.swift").contains("links the members' dynamic libraries"))
                #expect(try Fixture.text("\(root)/fleet/packages/optics/.compose/Lens Macro/Macro.swift") == "macro")
                #expect(try Fixture.exists("\(root)/fleet/Tests/optics/optics.swift"))
            }
        }

        @Test func `a second run leaves nothing of a member that is gone, and a member not tested has no tests`() throws {
            try Fixture.folder(Self.files) { root in
                var optics = try Self.optics(at: root)
                var prisms = optics
                prisms.name = "prisms"
                prisms.manifest = .init(name: "prisms", toolsVersion: Fixture.tools, targets: [.init(name: "Prism", kind: .regular)])
                try Self.write([optics, prisms], into: "\(root)/fleet")
                #expect(try Fixture.exists("\(root)/fleet/packages/prisms"))
                optics.tested = false
                optics.launched = false
                try Self.write([optics], into: "\(root)/fleet")
                #expect(try !Fixture.exists("\(root)/fleet/packages/prisms"))
                #expect(try !Fixture.exists("\(root)/fleet/Tests"))
                #expect(try !Fixture.exists("\(root)/fleet/packages/optics/.compose"))
                #expect(try !Fixture.exists("\(root)/fleet/Sources/Composed Libraries"))
                #expect(try Fixture.text("\(root)/fleet/packages/optics/Package.swift").contains("let omitted: Swift.Set<Swift.String> = [\"Lens Tests\"]"))
            }
        }

        @Test func `each stage has a target with a source of its own`() throws {
            try Fixture.folder(["p/Package.swift": ""]) { root in
                let members = try (0...1).map { index in
                    var member = try Fixture.member(
                        .init(_unchecked: "p\(index)"),
                        at: "\(root)/p",
                        entries: ["Package.swift"],
                        .init(name: "p", toolsVersion: Fixture.tools, targets: [.init(name: .init(_unchecked: "T\(index)"), kind: .regular)])
                    )
                    member.files = Fleet.Composition.Stage.most
                    return member
                }
                try Self.write(members, into: "\(root)/fleet")
                #expect(try Fixture.text("\(root)/fleet/Sources/Composed Stage 1/Composed Stage 1.swift") == Self.note)
                #expect(try Fixture.exists("\(root)/fleet/Sources/Composed Stage 2"))
                #expect(try !Fixture.exists("\(root)/fleet/Sources/Composed Stage 3"))
            }
        }

        @Test func `a folder without a name, or with the name of a member, is refused`() throws {
            let optics = `Fleet.Composition Tests`.optics()
            #expect(throws: Fleet.Error.configuration("/ has no name to give the package")) { try Self.write([optics], into: "/") }
            #expect(throws: Fleet.Error.configuration("the directory /none/Optics has the name of the member optics; give the composition another name")) {
                try Self.write([optics], into: "/none/Optics")
            }
        }

        @Test func `what the disk refuses is said with what was tried`() throws {
            try Fixture.folder(["file": "text"]) { root in
                func refusal(_ act: () throws -> Swift.Void) -> Swift.String {
                    do {
                        try act()
                        return "none"
                    } catch { return "\(error)" }
                }
                let below = File.Path("\(root)/file/below")
                #expect(refusal { try Fleet.Composition.make(below) }.contains("cannot create \(below): "))
                #expect(refusal { try Fleet.Composition.write("", at: below) }.contains("cannot write \(below): "))
                #expect(refusal { try Fleet.Composition.link(at: below, to: below) }.contains("cannot link \(below) to \(below): "))
                #expect(refusal { _ = try Fleet.Composition.text(at: below) }.contains("cannot read \(below): "))
                #expect(refusal { _ = try Fleet.Composition.swiftFiles(in: File.Directory(below)) }.contains("cannot list \(below): "))
                #expect(refusal { _ = try Fleet.Composition.path("") }.contains(" is not a path: "))
            }
        }

        static func member(_ name: Package.Name, tools: Version.Tools, platforms: [Package.Platform.Deployment]? = nil, tests: [Package.Target.Name] = []) throws -> Fleet.Composition.Member {
            try Fixture.member(
                name,
                at: "/checkouts/\(name)",
                .init(
                    name: name,
                    toolsVersion: tools,
                    targets: [.init(name: .init(_unchecked: "\(name) Target"), kind: .regular)] + tests.map { .init(name: $0, kind: .test) },
                    platforms: platforms
                )
            )
        }

        @Test func `the platforms of the root package are the highest any member states, in the order of their names`() throws {
            let (low, high) = (Version.Tools(major: 26, minor: 0), Version.Tools(major: 27, minor: 0))
            let composition = try Fleet.Composition([
                try Self.member("a", tools: Fixture.tools, platforms: [.init(platform: .macOS, version: high), .init(platform: .iOS, version: low)]),
                try Self.member("b", tools: Fixture.tools, platforms: [.init(platform: .macOS, version: low), .init(platform: .iOS, version: high)]),
                try Self.member("c", tools: Fixture.tools),
            ])
            #expect(composition.platforms == [.init(platform: .iOS, version: high), .init(platform: .macOS, version: high)])
        }

        @Test func `a composition without members states the tools of 6 0`() throws {
            #expect(try Fleet.Composition([]).tools == .init(major: 6, minor: 0))
        }

        @Test(arguments: [(Version.Tools(major: 5, minor: 10), false), (Version.Tools(major: 6, minor: 0), true), (Version.Tools(major: 6, minor: 1), true)])
        func `the tests are built in the language mode of Swift 5 where the tools know language modes`(tools: Version.Tools, states: Swift.Bool) throws {
            let manifest = try Fleet.Composition([try Self.member("a", tools: tools, tests: ["A Tests"])]).manifest(name: "fleet")
            #expect(manifest.contains("swiftSettings: [.swiftLanguageMode(.v5)]") == states)
        }

        @Test func `a text is written as a literal that gives it back`() {
            #expect(Fleet.Composition.literal("a\\b\"c\nd") == #""a\\b\"c\nd""#)
        }

        @Test func `the renamed test targets are in the order of their names`() throws {
            let tests: [Package.Target.Name] = ["B Tests", "A Tests"]
            let (a, b) = (try Self.member("a", tools: Fixture.tools, tests: tests), try Self.member("b", tools: Fixture.tools, tests: tests))
            #expect(try Fleet.Composition([a, b]).renamed(in: a) == ["A Tests", "B Tests"])
        }

        @Test func `a member that states no macOS has its tests raised to that of the testing libraries`() throws {
            let a = try Self.member("a", tools: Fixture.tools, tests: ["A Tests"])
            let composition = try Fleet.Composition([a], testing: .init(major: 14, minor: 0))
            #expect(composition.raisedTriple(of: a)?.hasSuffix("-apple-macosx14.0") == true)
        }

        @Test func `a build command without a version number gives no lowest macOS`() {
            #expect(Fleet.Composition.minimum(inBuildCommands: "platform MACOS\nminos .\n") == nil)
        }

        @Test func `of two members with one target the folded one leaves, whichever comes first`() throws {
            func member(_ name: Package.Name) throws -> Fleet.Composition.Member {
                try Fixture.member(name, at: "/checkouts/\(name)", .init(name: name, toolsVersion: Fixture.tools, targets: [.init(name: "ISO", kind: .regular)]))
            }
            let composition = try Fleet.Composition([try member("iso-8601"), try member("iso-publications")])
            #expect(composition.members.map(\.name) == ["iso-publications"])
            #expect(composition.departures.map(\.detail) == ["iso-publications also declares its target \"ISO\"; iso-8601 is left out"])
            #expect(Fleet.Composition.folded("iso-publications", "iso", target: "ISO") == "iso")
            #expect(Fleet.Composition.folded("lens", "kit", target: "Lens Kit") == "lens")
            #expect(Fleet.Composition.folded("kit", "lens", target: "Lens") == "lens")
        }
    }
#endif
