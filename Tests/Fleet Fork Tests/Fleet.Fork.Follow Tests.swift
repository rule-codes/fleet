#if Command
    import Git
    import Package_Manager_Model
    import Path
    import Fleet
    import Testing
    import Version

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.Follow Tests` {
        typealias Follow = Fleet.Fork.Follow

        static let folders = Follow.Folders(tests: ["Tests/BoxTests"], sources: ["Sources/Box", "Sources/CBox"])

        static func files(_ contents: [Git.Path: Swift.String]) -> [Git.Path: Follow.File] {
            contents.mapValues { .init(mode: "100644", object: $0) }
        }

        static func follow(
            fork: [Git.Path: Swift.String],
            from base: [Git.Path: Swift.String],
            to tag: [Git.Path: Swift.String]
        ) -> Follow {
            Follow(fork: files(fork), from: files(base), to: files(tag), folders: Self.folders)
        }

        @Test func `a file under a test target is the upstream's at the tag, also where the fork had changed or removed it`() {
            let follow = Self.follow(
                fork: ["Tests/BoxTests/A.swift": "1", "Tests/BoxTests/B.swift": "own", "Tests/BoxTests/Own.swift": "own"],
                from: ["Tests/BoxTests/A.swift": "1", "Tests/BoxTests/B.swift": "1", "Tests/BoxTests/C.swift": "1"],
                to: [
                    "Tests/BoxTests/A.swift": "2", "Tests/BoxTests/B.swift": "1", "Tests/BoxTests/C.swift": "1",
                    "Tests/BoxTests/Fixtures/new.json": "1",
                ]
            )
            #expect(
                follow.tree
                    == Self.files([
                        "Tests/BoxTests/A.swift": "2", "Tests/BoxTests/B.swift": "1", "Tests/BoxTests/C.swift": "1",
                        "Tests/BoxTests/Fixtures/new.json": "1", "Tests/BoxTests/Own.swift": "own",
                    ])
            )
            #expect(follow.lost == ["Tests/BoxTests/B.swift", "Tests/BoxTests/C.swift"])
        }

        @Test func `a file under Tests outside every target follows the upstream unless the fork removed it`() {
            let follow = Self.follow(
                fork: ["Tests/data.json": "own"],
                from: ["Tests/data.json": "1", "Tests/CMakeLists.txt": "1"],
                to: ["Tests/data.json": "2", "Tests/CMakeLists.txt": "2", "Tests/more.json": "1"]
            )
            #expect(follow.tree == Self.files(["Tests/data.json": "2", "Tests/more.json": "1"]))
            #expect(follow.kept == ["Tests/CMakeLists.txt"])
        }

        @Test func `a source file the fork replaced, added or removed stays the fork's, and is named where the upstream changed it`() {
            let follow = Self.follow(
                fork: ["Sources/Box/A.swift": "own", "Sources/Box/B.swift": "own", "Sources/Box/Own.swift": "own", "Sources/Box/D.swift": "own"],
                from: ["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "1", "Sources/Box/C.swift": "1"],
                to: ["Sources/Box/A.swift": "2", "Sources/Box/B.swift": "1", "Sources/Box/C.swift": "2", "Sources/Box/D.swift": "1"]
            )
            #expect(follow.tree == Self.files(["Sources/Box/A.swift": "own", "Sources/Box/B.swift": "own", "Sources/Box/Own.swift": "own", "Sources/Box/D.swift": "own"]))
            #expect(follow.kept == ["Sources/Box/A.swift", "Sources/Box/C.swift", "Sources/Box/D.swift"])
        }

        @Test func `a source file that is new, and one the fork left unchanged, is the upstream's`() {
            let follow = Self.follow(
                fork: ["Sources/Box/A.swift": "1", "LICENSE-MIT": "own"],
                from: ["Sources/Box/A.swift": "1", "Sources/CBox/box.c": "1"],
                to: ["Sources/Box/A.swift": "2", "Sources/Box/New.swift": "1", "Sources/CBox/box.c": "1", "Sources/CBox/new.c": "1", "docs/new.md": "1"]
            )
            #expect(
                follow.tree == Self.files(["Sources/Box/A.swift": "2", "Sources/Box/New.swift": "1", "Sources/CBox/new.c": "1", "LICENSE-MIT": "own"])
            )
            #expect(follow.changed == ["Sources/Box/A.swift"])
            #expect(follow.new == ["Sources/Box/New.swift", "Sources/CBox/new.c"])
            #expect(follow.orphans == ["Sources/CBox/new.c"])
            #expect(follow.left == ["docs/new.md"])
        }

        @Test func `each file the upstream deleted is named with what becomes of it`() {
            let follow = Self.follow(
                fork: ["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "own", "Tests/BoxTests/A.swift": "own"],
                from: ["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "1", "Sources/Box/C.swift": "1", "Tests/BoxTests/A.swift": "1"],
                to: [:]
            )
            #expect(follow.tree == Self.files(["Sources/Box/B.swift": "own"]))
            #expect(
                follow.deletions == [
                    .init(path: "Sources/Box/A.swift", standing: .removed),
                    .init(path: "Sources/Box/B.swift", standing: .kept),
                    .init(path: "Sources/Box/C.swift", standing: .absent),
                    .init(path: "Tests/BoxTests/A.swift", standing: .removed),
                ]
            )
            let report = follow.report(renamed: ["Sources/Box/B.swift": "Sources/Box/E.swift"])
            #expect(report.contains { $0.contains("B.swift") && $0.hasSuffix("renamed it to Sources/Box/E.swift)") })
        }

        @Test func `no manifest of the root changes, whatever the upstream did to it`() {
            let follow = Self.follow(
                fork: ["Package.swift": "1", "Package@swift-6.0.swift": "1"],
                from: ["Package.swift": "1", "Package@swift-6.0.swift": "1"],
                to: ["Package.swift": "2", "Package@swift-6.4.swift": "1"]
            )
            #expect(follow.tree == Self.files(["Package.swift": "1", "Package@swift-6.0.swift": "1"]))
        }

        @Test func `the folders of targets are read from the path stated, else from where SwiftPM looks`() throws {
            let manifest = Package.Manifest.Evaluation(
                name: "box",
                toolsVersion: try #require(.init(parsing: "6.0")),
                targets: [
                    .init(name: "Box", kind: .regular),
                    .init(name: "CBox", kind: .regular, path: "./C/Box/"),
                    .init(name: "BoxTests", kind: .test),
                    .init(name: "MoreTests", kind: .test, path: "More"),
                    .init(name: "Root", kind: .regular, path: ".", sources: ["Root"]),
                ]
            )
            let folders = Follow.Folders(manifest, holding: ["Source/Box/A.swift", "Tests/BoxTests/A.swift", "Sources/Boxes/A.swift"])
            #expect(folders == .init(tests: ["Tests/BoxTests", "More"], sources: ["Source/Box", "C/Box", "Root"]))
        }

        @Test func `the manifest's changes name each part the upstream added, removed or changed`() throws {
            let old = Package.Manifest.Evaluation(
                name: "box",
                toolsVersion: try #require(.init(parsing: "6.0")),
                products: [.init(name: "Box", kind: .library(.automatic), targets: ["Box"])],
                targets: [.init(name: "Box", kind: .regular), .init(name: "Same", kind: .regular), .init(name: "Old", kind: .regular)],
                traits: [.init(name: "Fast")]
            )
            let new = Package.Manifest.Evaluation(
                name: "box",
                toolsVersion: try #require(.init(parsing: "6.2")),
                products: [.init(name: "Box", kind: .library(.automatic), targets: ["Box", "New"])],
                targets: [.init(name: "Box", kind: .regular, path: "Box"), .init(name: "Same", kind: .regular), .init(name: "New", kind: .regular)]
            )
            let changes = Follow.Manifest(from: old, to: new).changes
            #expect(changes.first?.hasPrefix("tools version") == true)
            #expect(changes.dropFirst() == ["product Box: changed", "trait Fast: removed", "target Box: changed", "target New: added", "target Old: removed"])
        }

        @Test func `Git's list of files gives each its mode and object, and a line that is none is passed over`() throws {
            let listed = "100644 blob a1\tSources/A B.swift\0" + "120000 blob b2\tlink\0" + "no tab\0" + "100644 a1\tshort\0"
            #expect(
                try Follow.File.files(listed: listed) == ["Sources/A B.swift": .init(mode: "100644", object: "a1"), "link": .init(mode: "120000", object: "b2")]
            )
            #expect(throws: Git.Path.Error.self) { try Follow.File.files(listed: "100644 blob a1\t../out\0") }
        }

        @Test func `a target at the root that names no folder of its own takes every file but the hidden ones`() throws {
            let manifest = Package.Manifest.Evaluation(
                name: "box",
                toolsVersion: try #require(.init(parsing: "6.0")),
                targets: [.init(name: "Box", kind: .regular, path: ".")]
            )
            let root = Follow.Folders(manifest, holding: [])
            #expect(root == .init(tests: [], sources: [], root: true))
            #expect(root.isSource("a.c"))
            #expect(!root.isSource(".github/a.yml"))
            #expect(root.union(Self.folders) == .init(tests: Self.folders.tests, sources: Self.folders.sources, root: true))
            #expect(Self.folders.union(Self.folders) == Self.folders)
        }

        @Test func `a file is of the deepest folder that holds it`() {
            let folders = Follow.Folders(tests: [], sources: ["Sources", "Sources/Box", "Sources/Box/Deep/Er"])
            #expect(folders.source(of: "Sources/Box/A.swift") == "Sources/Box")
            #expect(folders.source(of: "Other/A.swift") == nil)
        }

        @Test func `a test the fork had removed too is absent, and a file the upstream left alone is counted as its own`() {
            let follow = Self.follow(
                fork: ["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "own"],
                from: ["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "1", "Tests/BoxTests/A.swift": "1"],
                to: ["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "1"]
            )
            #expect(follow.deletions == [.init(path: "Tests/BoxTests/A.swift", standing: .absent)])
            #expect(follow.tree == Self.files(["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "own"]))
            #expect(follow.changed.isEmpty)
            let sides = follow.sides(of: Self.files(["Sources/Box/A.swift": "1", "Sources/Box/B.swift": "1"]))
            #expect(sides == (upstream: 1, fork: 1))
            #expect(follow.sides(of: [:]) == (upstream: 0, fork: 2))
        }

        @Test func `the folders that hold a file are all those above it`() {
            #expect(Fleet.Fork.Follow.Folders.held(by: ["a/b/c.swift", "a/d/e/f.swift", "g.swift"]) == ["a", "a/b", "a/d", "a/d/e"])
        }

        @Test func `the report names every file under what becomes of it`() {
            let follow = Self.follow(
                fork: ["Tests/BoxTests/A.swift": "own", "Tests/BoxTests/D.swift": "own", "Sources/Box/A.swift": "1", "Sources/Box/B.swift": "own"],
                from: ["Tests/BoxTests/A.swift": "1", "Tests/BoxTests/D.swift": "1", "Sources/Box/A.swift": "1", "Sources/Box/B.swift": "1"],
                to: [
                    "Tests/BoxTests/A.swift": "2", "Tests/BoxTests/B.swift": "1", "Sources/Box/A.swift": "2", "Sources/Box/B.swift": "2", "Sources/Box/C.swift": "1",
                    "Sources/CBox/c.c": "1", "docs/a.md": "1",
                ]
            )
            #expect(
                follow.report(renamed: ["Tests/BoxTests/D.swift": "Tests/BoxTests/B.swift"]) == [
                    "test files taken from the upstream: 2", "  Tests/BoxTests/A.swift (the fork's own change to it is gone)", "  Tests/BoxTests/B.swift",
                    "source files that are new in the upstream, taken: 2", "  Sources/Box/C.swift",
                    "  Sources/CBox/c.c (the fork has no file of this target: remove it if the fork has replaced the target)",
                    "files the fork left unchanged, taken as the upstream changed them: 1", "  Sources/Box/A.swift",
                    "files the upstream changed and the fork has replaced, added or removed, left as the fork has them: 1", "  Sources/Box/B.swift",
                    "files that are new in the upstream and belong to no target, not taken: 1", "  docs/a.md", "files the upstream deleted: 1",
                    "  Tests/BoxTests/D.swift (removed here too, with the fork's own change to it; the upstream renamed it to Tests/BoxTests/B.swift)",
                ]
            )
        }

        @Test func `platforms and dependencies are compared by name, and of two parts of one name the first counts`() throws {
            let tools = try #require(Version.Tools(parsing: "6.0"))
            func manifest(_ version: Version.Tools, path: Swift.String) -> Package.Manifest.Evaluation {
                .init(
                    name: "box",
                    toolsVersion: tools,
                    dependencies: [.init(source: .fileSystem(identity: "lid", path: path))],
                    targets: [.init(name: "Box", kind: .regular), .init(name: "Box", kind: .test)],
                    platforms: [.init(platform: .macOS, version: version)]
                )
            }
            let old = manifest(.init(major: 13, minor: 0), path: "/a")
            #expect(Follow.Manifest(from: old, to: old).changes.isEmpty)
            let changes = Follow.Manifest(from: old, to: manifest(.init(major: 14, minor: 0), path: "/b")).changes
            #expect(changes == ["platform \(Package.Platform.macOS): changed", "dependency lid: changed"])
        }
    }
#endif
