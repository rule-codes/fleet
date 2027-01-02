#if Command
    import Fleet_Command_Test_Support
    import Compiler
    import Compiler_Symbol
    import File_System
    import JSON
    import Fleet
    import Fleet_Fork
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    extension Fleet.Application.Fork.Surface {
        @Suite(.instance) struct Test {
            #if os(macOS)
                @Test(.hang)
                func `what the original obsoletes at the fork's version of macOS is not missing, and what it still offers there is`() async throws {
                    typealias Repository = Fleet.Application.Fork.Oracle.Test
                    let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                    let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-version-"))
                    defer { try? root.delete.recursive() }
                    let (upstream, checkout) = ("\(root.path)/upstream", "\(root.path)/fork")
                    let old = "@available(macOS, obsoleted: 14) public struct Old { public var value = 1 }\n"
                    for (side, version, source) in [(upstream, "v12", old + "public struct Lost {}\n"), (checkout, "v15", old)] {
                        try Fleet.Application.Compose.make("\(side)/Sources/M")
                        try Fleet.Application.Compose.write(
                            "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", platforms: [.macOS(.\(version))], "
                                + "products: [.library(name: \"M\", targets: [\"M\"])], targets: [.target(name: \"M\")])\n",
                            at: "\(side)/Package.swift"
                        )
                        try Fleet.Application.Compose.write(source, at: "\(side)/Sources/M/M.swift")
                        for arguments in Repository.commits { try Repository.git(arguments, at: side) }
                    }
                    let inventory = try Fleet.Application.Fork.Pins.Test.stated(upstream, of: checkout, in: "\(root.path)")
                    let checked = try await Fleet.Application.Fork.Surface(work: "\(root.path)/work", inventory: inventory).check(checkout)
                    let gaps = try checked.lines.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    #expect(checked.failed)
                    #expect(gaps.map { Swift.String($0["symbol"]) } == ["Lost"])
                    #expect(gaps.map { Swift.String($0["kind"]) } == ["missing"])
                }
            #endif

            @Test(.hang)
            func `a package with a trait that is off by default is compared with it on, and with the default traits alone`() async throws {
                typealias Repository = Fleet.Application.Fork.Oracle.Test
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-traits-"))
                defer { try? root.delete.recursive() }
                let (upstream, checkout) = ("\(root.path)/upstream", "\(root.path)/fork")
                let source = "#if Unstable\npublic struct New {}\npublic struct Newer {}\n#else\npublic struct Old {}\n#endif\n"
                for (side, source) in [(upstream, source), (checkout, "#if Unstable\npublic struct New {}\n#endif\n")] {
                    try Fleet.Application.Compose.make("\(side)/Sources/M")
                    try Fleet.Application.Compose.write(
                        "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"m\", "
                            + "products: [.library(name: \"M\", targets: [\"M\"])], traits: [.trait(name: \"Unstable\")], targets: [.target(name: \"M\")])\n",
                        at: "\(side)/Package.swift"
                    )
                    try Fleet.Application.Compose.write(source, at: "\(side)/Sources/M/M.swift")
                    for arguments in Repository.commits { try Repository.git(arguments, at: side) }
                }
                let inventory = try Fleet.Application.Fork.Pins.Test.stated(upstream, of: checkout, in: "\(root.path)")
                let checked = try await Fleet.Application.Fork.Surface(work: "\(root.path)/work", inventory: inventory).check(checkout)
                let gaps = try checked.lines.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                #expect(checked.failed)
                #expect(gaps.map { Swift.String($0["symbol"]) } == ["Newer", "Old"])
            }

            @Test(.hang)
            func `what a re-exported type's module declares in an extension is not missing, and what it declares nowhere is`() async throws {
                typealias Repository = Fleet.Application.Fork.Oracle.Test
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-reexport-"))
                defer { try? root.delete.recursive() }
                let (upstream, checkout) = ("\(root.path)/upstream", "\(root.path)/fork")
                let written = "public struct S {\n    public func kept() {}\n    public func moved() {}\n    public func lost() {}\n}\n"
                let split = "public struct S {\n    public func kept() {}\n}\nextension S {\n    public func moved() {}\n}\n"
                for (side, source) in [(upstream, written), (checkout, split)] {
                    let dependency = "\(side)-dependency/a"
                    try Fleet.Application.Compose.make("\(dependency)/Sources/A")
                    try Fleet.Application.Compose.write(
                        "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"a\", "
                            + "products: [.library(name: \"A\", targets: [\"A\"])], targets: [.target(name: \"A\")])\n",
                        at: "\(dependency)/Package.swift"
                    )
                    try Fleet.Application.Compose.write(source, at: "\(dependency)/Sources/A/A.swift")
                    try Fleet.Application.Compose.make("\(side)/Sources/M")
                    try Fleet.Application.Compose.write(
                        "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", "
                            + "products: [.library(name: \"M\", targets: [\"M\"])], dependencies: [.package(path: \"\(dependency)\")], "
                            + "targets: [.target(name: \"M\", dependencies: [.product(name: \"A\", package: \"a\")])])\n",
                        at: "\(side)/Package.swift"
                    )
                    try Fleet.Application.Compose.write("@_exported import struct A.S\n", at: "\(side)/Sources/M/M.swift")
                    for arguments in Repository.commits { try Repository.git(arguments, at: side) }
                }
                let inventory = try Fleet.Application.Fork.Pins.Test.stated(upstream, of: checkout, in: "\(root.path)")
                let checked = try await Fleet.Application.Fork.Surface(work: "\(root.path)/work", inventory: inventory).check(checkout)
                let gaps = try checked.lines.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                #expect(checked.failed)
                #expect(gaps.map { Swift.String($0["symbol"]) } == ["S.lost()"])
                #expect(gaps.map { Swift.String($0["module"]) } == ["M"])
            }

            @Test
            func `the module map of a C target at the package's root is found`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-root-"))
                defer { try? root.delete.recursive() }
                let include = "\(root.path)/CRoot/include"
                try Fleet.Application.Compose.make(include)
                try Fleet.Application.Compose.write("module CRoot {}\n", at: "\(include)/module.modulemap")

                let arguments = Fleet.Application.Fork.Surface.clang(of: "\(root.path)", build: "\(root.path)/.build", targets: [:])
                #expect(arguments.contains("-fmodule-map-file=\(include)/module.modulemap"))
                #expect(arguments.contains("-I\(include)"))
            }

            @Test
            func `the module maps of a package are those of its C targets and of its system libraries`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-tests-"))
                defer { try? root.delete.recursive() }
                let sources = "\(root.path)/Sources"
                for directory in ["CTarget/include", "_CSystem", "Library"] {
                    try Fleet.Application.Compose.make("\(sources)/\(directory)")
                }
                for file in ["CTarget/include/module.modulemap", "_CSystem/module.modulemap", "Library/Library.swift"] {
                    try Fleet.Application.Compose.write("", at: "\(sources)/\(file)")
                }

                let arguments = Fleet.Application.Fork.Surface.clang(of: "\(root.path)", build: "\(root.path)/.build", targets: [:])

                #expect(
                    arguments == [
                        "-Xcc", "-fmodule-map-file=\(sources)/CTarget/include/module.modulemap",
                        "-Xcc", "-fmodule-map-file=\(sources)/_CSystem/module.modulemap",
                        "-Xcc", "-I\(sources)/CTarget/include",
                        "-Xcc", "-I\(sources)/_CSystem",
                    ]
                )
            }

            @Test
            func `the module map of a target that the manifest leaves out on this platform is not read`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-platform-"))
                defer { try? root.delete.recursive() }
                let package = "\(root.path)"
                let dependency = "\(package)/.build/checkouts/dependency"
                for include in ["\(package)/Sources/GRDBSQLite", "\(package)/Sources/SQLite3", "\(dependency)/Sources/CTarget"] {
                    try Fleet.Application.Compose.make("\(include)/include")
                    try Fleet.Application.Compose.write("", at: "\(include)/include/module.modulemap")
                }
                let described = #"{"targets": [{"name": "GRDBSQLite", "path": "Sources/GRDBSQLite"}, {"name": "GRDB", "path": "GRDB"}]}"#
                let paths = try #require(Fleet.Application.Fork.Surface.paths(described: described))

                let arguments = Fleet.Application.Fork.Surface.clang(of: package, build: "\(package)/.build", targets: [package: paths])

                #expect(
                    arguments == [
                        "-Xcc", "-fmodule-map-file=\(package)/Sources/GRDBSQLite/include/module.modulemap",
                        "-Xcc", "-fmodule-map-file=\(dependency)/Sources/CTarget/include/module.modulemap",
                        "-Xcc", "-I\(package)/Sources/GRDBSQLite/include",
                        "-Xcc", "-I\(dependency)/Sources/CTarget/include",
                    ]
                )
            }

            private static func symbol(_ name: Swift.String, spi: Swift.Bool = false) -> Swift.String {
                """
                {"kind": {"identifier": "swift.struct", "displayName": "Structure"}, "identifier": {"precise": "s:1M\(name.count)\(name)V", "interfaceLanguage": "swift"},
                 "pathComponents": ["\(name)"], "names": {"title": "\(name)"}, "accessLevel": "public",\(spi ? " \"spi\": true," : "")
                 "declarationFragments": [{"kind": "keyword", "spelling": "struct"}, {"kind": "text", "spelling": " "}, {"kind": "identifier", "spelling": "\(name)"}]}
                """
            }

            private static func graph(_ symbols: [Swift.String]) -> Swift.String {
                #"{"metadata": {"formatVersion": {"major": 0, "minor": 6, "patch": 0}, "generator": "swift"}, "module": {"name": "M", "platform": {}}, "symbols": ["#
                    + symbols.joined(separator: ", ") + #"], "relationships": []}"#
            }

            @Test(.hang) func `an original is compared as it is at the fork's version of macOS, which the fork's manifest states`() async throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-minimum-"))"
                try Fleet.Application.Compose.make(root)
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Compose.write(
                    "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", platforms: [.iOS(.v17), .macOS(.v15)])\n",
                    at: "\(root)/Package.swift"
                )
                #expect(try Fleet.Application.Fork.Surface.minimum(of: root, on: "linux") == nil)
                let version = try #require(try Fleet.Application.Fork.Surface.minimum(of: root, on: "macos"))
                #expect(version == .init(major: 15, minor: 0))

                let old = Self.symbol("Old").replacing(#""names""#, with: #""availability": [{"domain": "macOS", "obsoleted": {"major": 14}}], "names""#)
                let theirs = [try Compiler.Symbol.Graph(parsing: Swift.Array(Self.graph([old, Self.symbol("Lost")]).utf8))]
                let ours = [try Compiler.Symbol.Graph(parsing: Swift.Array(Self.graph([]).utf8))]
                let side = try await Fleet.Application.Fork.Surface.side(of: root, roots: [root])
                let at = Fleet.Application.Fork.Surface.judged(theirs, beside: ours, on: (side, side), at: version)
                #expect(at.gaps.map { "\($0.symbol)" } == ["Lost"])
                #expect(at.line?.contains("Old") == true)
                let without = Fleet.Application.Fork.Surface.judged(theirs, beside: ours, on: (side, side), at: nil)
                #expect(without.gaps.map { "\($0.symbol)" } == ["Lost", "Old"])
                #expect(without.line == nil)
            }

            @Test func `the lines of two comparisons are said once each, in order`() {
                #expect(
                    Fleet.Application.Fork.Surface.said(["b", nil, "a", "b"], of: "rule-forks/a-m")
                        == "rule codes fork surface: rule-forks/a-m: a\nrule codes fork surface: rule-forks/a-m: b\n"
                )
                #expect(Fleet.Application.Fork.Surface.said([nil], of: "rule-forks/a-m").isEmpty)
            }

            @Test func `the products of a build are its debug folders, wherever the build system puts them`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-fork-surface-tests", key: "", suffix: "")
                let build = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-fork-surface-products-"))"
                defer { Fleet.Application.Sweep.remove(build) }
                #expect(Fleet.Application.Fork.Surface.products(in: build) == ["\(build)/debug/Modules", "\(build)/debug"])
                for folder in ["Release", "Debug-linux", "Debug"] { try Fleet.Application.Compose.make("\(build)/out/Products/\(folder)") }
                #expect(Fleet.Application.Fork.Surface.products(in: build) == ["\(build)/out/Products/Debug", "\(build)/out/Products/Debug-linux"])

                let generated = "\(build)/out/Intermediates.noindex/GeneratedModuleMaps-linux"
                try Fleet.Application.Compose.make(generated)
                for file in ["B.modulemap", "A.modulemap", "A.h"] { try Fleet.Application.Compose.write("", at: "\(generated)/\(file)") }
                #expect(
                    Fleet.Application.Fork.Surface.clang(of: "/none", build: build, targets: [:])
                        == ["-Xcc", "-fmodule-map-file=\(generated)/A.modulemap", "-Xcc", "-fmodule-map-file=\(generated)/B.modulemap"]
                )
                #expect(Fleet.Application.Fork.Surface.text("\(build)/none") == nil)
                #expect(Fleet.Application.Fork.Surface.entries(of: "\(build)/none").isEmpty)
                #expect(Fleet.Application.Fork.Surface.paths(described: "error: no manifest") == nil)
            }

            #if !os(Windows)
                static let swift = """
                    side=${PWD##*/}
                    failed() { [ -e "$ANSWERS/$1" ] && { cat "$ANSWERS/$1"; return 0; }; return 1; }
                    case "$*" in
                      *dump-package*) cat "$ANSWERS/dump";;
                      *dump-symbol-graph*)
                        if failed "clang-$side"; then exit 1; fi
                        if [ -e Package.resolved ] && failed pinned; then exit 1; fi
                        if failed "graphs-$side"; then exit 1; fi
                        echo "Working copy of https://github.com/a/$side resolved at 1.0.0 (abc)"
                        mkdir -p .build/debug; touch .build/debug/M.swiftmodule
                        mkdir -p "$ANSWERS/out/$side"; cp "$ANSWERS/$side.json" "$ANSWERS/out/$side/M.symbols.json"
                        [ -e "$ANSWERS/unsaid" ] || echo "Files written to $ANSWERS/out/$side";;
                      *symbolgraph-extract*)
                        if failed "spi-$side"; then exit 1; fi
                        while [ "$1" != -output-dir ]; do shift; done
                        file="$ANSWERS/$side-spi.json"; case "$2" in *-default-spi) file="$ANSWERS/$side-default.json";; esac
                        if [ -e "$file" ]; then cp "$file" "$2/M.symbols.json"; fi;;
                      *describe*) cat "$ANSWERS/described" 2>/dev/null || echo '{"targets": [{"path": "Sources/C"}]}';;
                      build*) if failed "build-$side"; then exit 1; fi; mkdir -p .build/debug; touch .build/debug/M.swiftmodule;;
                    esac
                    """

                static let repository = """
                    set -e; cd "$1"
                    export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
                    git init -q -b main .; git add -A -f .; git commit -q -m 1; git tag 1.0.0; git tag 1.1.0
                    git remote add origin https://github.com/rule-forks/a-m
                    """

                private static func dump(_ traits: Swift.String) -> Swift.String {
                    #"{"cLanguageStandard": null, "cxxLanguageStandard": null, "defaultLocalization": null, "dependencies": [], "name": "m", "#
                        + #""packageKind": {"root": ["/m"]}, "pkgConfig": null, "platforms": [], "products": [], "providers": null, "#
                        + #""swiftLanguageVersions": null, "targets": [], "toolsVersion": {"_version": "6.0.0"}, "traits": ["# + traits + "]}"
                }

                private static func stage(
                    upstream: [Swift.String] = ["Kept", "Lost"],
                    fork: [Swift.String] = ["Kept"],
                    missing: [Swift.String] = [],
                    traits: Swift.Bool = false,
                    files: [Swift.String: Swift.String] = [:]
                ) async throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("swift", Self.swift)
                    try stage.tool("curl", "echo '404' >&2; exit 22")
                    for side in ["upstream", "fork"] {
                        try stage.write(
                            "// swift-tools-version: 6.0\nlet package = Package(name: \"m\"\(traits ? ", traits: [.trait(name: \"New\")]" : ""))\n",
                            to: "\(side)/Package.swift"
                        )
                        try stage.write("module C {}\n", to: "\(side)/Sources/C/include/module.modulemap")
                    }
                    for (file, text) in files { try stage.write(text, to: "upstream/\(file)") }
                    for side in ["upstream", "fork"] {
                        let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", Self.repository, "sh", "\(stage.root)/\(side)"])
                        #expect(made.code == 0, "\(made.err)")
                    }
                    try stage.write(Self.graph(upstream.map { Self.symbol($0) }), to: "answers/upstream.json")
                    try stage.write(Self.graph(fork.map { Self.symbol($0) }), to: "answers/package.json")
                    try stage.write(Self.dump(#"{"name": "default", "enabledTraits": []}, {"name": "New", "enabledTraits": []}"#), to: "answers/dump")
                    let excludes = missing.map { #"{"what": ["\#($0)"], "reason": "on purpose", "detail": "nothing uses it", "kind": "missing"}"# }.joined(separator: ", ")
                    try stage.write(
                        #"{"placement": [{"repository": "rule-forks/a-m", "class": "fork", "upstream": "\#(stage.root)/upstream", "matches": "1.0.0", "excludes": [\#(excludes)]}]}"#,
                        to: "inventory.json"
                    )
                    return stage
                }

                @Test(.hang)
                func `both packages are built without their programs, with the module maps of their own targets`() async throws {
                    let manifest = "// swift-tools-version: 6.0\nlet package = Package(name: \"m\", targets: [.executableTarget(name: \"x\")])\n"
                    let stage = try await Self.stage(files: ["Package.swift": manifest, "Sources/D/include/module.modulemap": "module D {}\n"])
                    try stage.write(manifest, to: "fork/Package.swift")
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains("Working copy of https://github.com/a/upstream resolved at 1.0.0 (abc)\n"))
                    let work = "work/rule-forks-a-m"
                    for side in ["upstream", "package"] {
                        let written = try stage.text("\(work)/\(side)/Package.swift")
                        #expect(written.hasPrefix(manifest))
                        #expect(written.contains("package.targets.removeAll"))
                        #expect(try stage.exists("\(work)/\(side)/Sources/C/include/module.modulemap"))
                    }
                    #expect(try stage.text("fork/Package.swift") == manifest)
                    let extracted = try #require(try stage.calls.first { $0.contains("symbolgraph-extract") && $0.contains("/upstream-spi ") })
                    #expect(extracted.contains("-fmodule-map-file=\(stage.root)/\(work)/upstream/Sources/C/include/module.modulemap"))
                    #expect(!extracted.contains("/Sources/D/"))
                }

                @Test(.hang)
                func `on macOS each declaration that is obsolete there is named once, of either build`() async throws {
                    let manifest = "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"m\", platforms: [.macOS(.v15)], traits: [.trait(name: \"New\")])\n"
                    let stage = try await Self.stage(fork: ["Kept", "Lost"], files: ["Package.swift": manifest])
                    try stage.write(manifest, to: "fork/Package.swift")
                    try stage.tool("swift", Self.swift.replacing(#"cat "$ANSWERS/dump""#, with: #"PATH="${PATH#*:}" exec swift "$@""#))
                    func old(_ name: Swift.String) -> Swift.String {
                        Self.symbol(name).replacing(#""names""#, with: #""availability": [{"domain": "macOS", "obsoleted": {"major": 14}}], "names""#)
                    }
                    let kept = [Self.symbol("Kept"), Self.symbol("Lost")]
                    try stage.write(Self.graph(kept + [old("First")]), to: "answers/upstream.json")
                    try stage.write(Self.graph(kept + [old("Second")]), to: "answers/upstream-default.json")
                    try stage.write(Self.graph(kept), to: "answers/package-default.json")
                    let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"], in: "\(root)/fork")
                            let checked = try await Fleet.Application.Fork.Surface(work: "\(root)/work", inventory: "\(root)/inventory.json").check(".", on: "macos")
                            #expect(!checked.failed)
                        }
                    }
                    let out = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
                    for name in ["First", "Second"] { #expect(out.split(separator: "\n").count { $0.hasPrefix("rule codes fork surface: rule-forks/a-m: ") && $0.contains(name) } == 1) }
                }

                private static func run(
                    _ stage: Fleet.Application.Stage,
                    _ options: Swift.String...,
                    exit code: Swift.Int32
                ) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(
                        ["fork", "surface", "--work", "\(stage.root)/work", "--inventory", "../inventory.json"] + options,
                        exit: code,
                        in: "fork",
                        environment: ["ANSWERS": "\(stage.root)/answers"]
                    )
                }

                @Test(.hang)
                func `what the fork lacks is a gap that fails, until the inventory lists it`() async throws {
                    let stage = try await Self.stage()
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains(" 1.0.0: 2 upstream symbols, 1 missing, 0 different, 0 relationships missing, 0 added, 0 SPI\n"))
                    #expect(ended.out.contains("rule-forks/a-m: 1 gaps not listed, 0 listed without a gap, 0 not read\n"))
                    #expect(ended.out.hasSuffix("rule codes fork surface: the gaps are in \(stage.root)/work/rule-forks-a-m/surface.jsonl\n"))
                    let gaps = try Fleet.Application.Sweep.lines("\(stage.root)/work/rule-forks-a-m/surface.jsonl")
                    #expect(gaps.map { Swift.String($0["symbol"]) } == ["Lost"])
                    #expect(try !stage.exists("answers/out/upstream"))

                    let listed = try await Self.stage(missing: ["Lost"])
                    let passed = try await Self.run(listed, "--output", "\(listed.root)/gaps.jsonl", "--tag", "1.1.0", exit: 0)
                    #expect(passed.out.contains("upstream 1.1.0: 2 upstream symbols, 1 missing, "))
                    #expect(passed.out.hasSuffix("the gaps are in \(listed.root)/gaps.jsonl\n"))
                    #expect(try listed.exists("gaps.jsonl"))
                }

                @Test(.hang)
                func `an accepted difference without a gap fails, and what only the fork has does not`() async throws {
                    let stale = try await Self.stage(fork: ["Kept", "Lost"], missing: ["Lost"])
                    let ended = try await Self.run(stale, exit: 1)
                    #expect(ended.out.contains("rule-forks/a-m: 0 gaps not listed, 1 listed without a gap, "))
                    let added = try await Self.stage(fork: ["Kept", "Lost", "More"])
                    let passed = try await Self.run(added, exit: 0)
                    #expect(passed.out.contains(" 0 missing, 0 different, 0 relationships missing, 1 added, 0 SPI\n"))
                }

                @Test(.hang)
                func `with a trait that is off by default the gaps of both builds count, each once`() async throws {
                    let stage = try await Self.stage(traits: true)
                    try stage.write(Self.graph([Self.symbol("Kept"), Self.symbol("Lost"), Self.symbol("Older")]), to: "answers/upstream-default.json")
                    try stage.write(Self.graph([Self.symbol("Kept")]), to: "answers/package-default.json")
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains("(2 upstream symbols; off by default: New), and with the default traits alone (3 upstream symbols; on: none)\n"))
                    #expect(ended.out.contains(" 2 missing, "))
                    #expect(try stage.calls.contains("swift build --traits default"))
                    try stage.write("\(stage.root)/work/rule-forks-a-m/upstream/Sources/M/M.swift:1:2: error: no such module 'N'\n", to: "answers/build-upstream")
                    let alone = try await Self.run(stage, exit: 1)
                    #expect(alone.out.contains("the original does not build with its default traits alone (Sources/M/M.swift:1:2: error: no such module 'N')\n"))
                    #expect(alone.out.contains("(2 upstream symbols; off by default: New) alone\n"))
                    try stage.write(Self.dump(#"{"name": "default", "enabledTraits": ["New"]}, {"name": "New", "enabledTraits": []}"#), to: "answers/dump")
                    let on = try await Self.run(stage, exit: 1)
                    #expect(!on.out.contains("off by default"))
                    Fleet.Application.Sweep.remove("\(stage.root)/answers/build-upstream")
                    try stage.write("// swift-tools-version: 6.0\nlet package = Package(name: \"m\")\n", to: "fork/Package.swift")
                    try stage.write(
                        Self.dump(#"{"name": "default", "enabledTraits": ["Old"]}, {"name": "New", "enabledTraits": []}, {"name": "Old", "enabledTraits": []}"#),
                        to: "answers/dump"
                    )
                    let some = try await Self.run(stage, exit: 1)
                    #expect(some.out.contains("off by default: New), and with the default traits alone (3 upstream symbols; on: Old)\n"))
                    #expect(try stage.calls.contains("swift build"))
                }

                @Test(.hang)
                func `an original that does not build with its pins is built without them`() async throws {
                    let stage = try await Self.stage(files: ["Package.resolved": "{}"])
                    try stage.write("error: the pinned version is gone\n", to: "answers/pinned")
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains("so it is built once more without that file\n"))
                    #expect(ended.out.contains(" 1 missing, "))
                    #expect(try stage.exists("work/rule-forks-a-m/logs/unpinned/upstream.log"))
                }

                @Test(.hang)
                func `an original that does not compile here is not compared, and that is no failure`() async throws {
                    let stage = try await Self.stage()
                    let error = "\(stage.root)/work/rule-forks-a-m/upstream/Sources/M/M.swift:1:2: error: no such module 'N'\n"
                    for file in ["graphs-upstream", "build-upstream"] { try stage.write(error, to: "answers/\(file)") }
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains(": the original does not compile there (Sources/M/M.swift:1:2: error: no such module 'N')\n"))
                    #expect(try stage.text("work/rule-forks-a-m/surface.jsonl").isEmpty)
                }

                @Test(.hang)
                func `a fork that cannot be compared is named with the cause, and the next one still is compared`() async throws {
                    let stage = try await Self.stage()
                    try stage.write("error: it broke\n", to: "answers/graphs-package")
                    let broken = try await Self.run(stage, "\(stage.root)/none", ".", exit: 2)
                    #expect(broken.out.contains("rule codes fork surface: \(stage.root)/none: not compared: "))
                    #expect(broken.out.contains("rule codes fork surface: .: not compared: "))
                    #expect(broken.out.contains("the compiler wrote no symbol graphs of the fork (error: it broke); see "))
                    #expect(!broken.out.contains("the gaps are in"))
                    Fleet.Application.Sweep.remove("\(stage.root)/answers/graphs-package")
                    let next = try await Self.run(stage, "\(stage.root)/none", ".", exit: 2)
                    #expect(next.out.contains(" 1 missing, "))
                    #expect(next.out.contains("the gaps are in"))
                }

                @Test(.hang)
                func `where the dump cannot read a C++ target the modules of the library products are compared from a build`() async throws {
                    let stage = try await Self.stage(traits: true)
                    try stage.write("In file included from <extract-api-includes>:1:\n", to: "answers/clang-upstream")
                    for (side, names) in [("upstream", ["Kept", "Lost"]), ("package", ["Kept"])] {
                        for file in ["\(side)-spi.json", "\(side)-default.json"] {
                            try stage.write(Self.graph(names.map { Self.symbol($0) }), to: "answers/\(file)")
                        }
                    }
                    try stage.write(Self.described(kind: "SwiftTarget"), to: "answers/described")
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains("so the modules of its library products are compared from a build (M); its other targets"))
                    #expect(ended.out.contains(" 1 missing, "))
                    #expect(try stage.calls.contains("swift build --enable-all-traits"))
                    #expect(try stage.calls.contains("swift build --traits default"))

                    try stage.write(Self.described(kind: "ClangTarget"), to: "answers/described")
                    let unread = try await Self.run(stage, exit: 2)
                    #expect(unread.out.contains("a library product has modules that are not Swift: M"))
                }

                private static func described(kind: Swift.String) -> Swift.String {
                    #"""
                    {"products": [{"name": "m", "type": {"library": ["automatic"]}, "targets": ["M"]}, {"name": "x", "type": {"executable": null}, "targets": ["x"]}],
                     "targets": [{"name": "M", "c99name": "M", "module_type": "\#(kind)", "path": "Sources/M"}, {"name": "C", "c99name": "C", "module_type": "ClangTarget", "path": "Sources/C"}]}
                    """#
                }

                @Test(.hang)
                func `an SPI declaration that the fork lacks is a gap of its own kind`() async throws {
                    let stage = try await Self.stage(fork: ["Kept", "Lost"], files: ["Sources/M/M.swift": "@_spi(Testing) public struct Inner {}\n"])
                    let inner = Self.symbol("Inner", spi: true)
                        .replacing(
                            #""names""#,
                            with: #""location": {"uri": "file://\#(stage.root)/work/rule-forks-a-m/upstream/Sources/M/M.swift", "position": {"line": 0, "character": 29}}, "names""#
                        )
                    try stage.write(Self.graph([inner]), to: "answers/upstream-spi.json")
                    try stage.write("@_spi(Testing) public struct Own {}\n", to: "fork/Sources/M/M.swift")
                    let own = Self.symbol("Own", spi: true)
                        .replacing(#""names""#, with: #""location": {"uri": "file://\#(stage.root)/fork/Sources/M/M.swift", "position": {"line": 0, "character": 29}}, "names""#)
                    try stage.write(Self.graph([own]), to: "answers/package-spi.json")
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains(" 0 missing, 0 different, 0 relationships missing, 1 added, 1 SPI\n"))
                    let gap = try #require(try Fleet.Application.Sweep.lines("\(stage.root)/work/rule-forks-a-m/surface.jsonl").first { Swift.String($0["kind"]) == "spi" })
                    #expect(Swift.String(gap["group"]) == "Testing")
                }

                @Test(.hang)
                func `a compiler that writes no graph, or one that cannot be read, is named with its log`() async throws {
                    let stage = try await Self.stage(traits: true)
                    let work = "\(stage.root)/work/rule-forks-a-m"
                    try stage.write("error: no build\n", to: "answers/build-package")
                    let unbuilt = try await Self.run(stage, exit: 2)
                    #expect(unbuilt.out.contains("the fork-default does not build (error: no build); see \(work)/logs/fork-default.log"))
                    try stage.write("error: no SPI\n", to: "answers/spi-package")
                    let unspoken = try await Self.run(stage, exit: 2)
                    #expect(unspoken.out.contains("the compiler wrote no SPI symbol graph of the fork's M (error: no SPI); see \(work)/logs/fork-spi-M.log"))
                    try stage.write("{", to: "answers/package.json")
                    let torn = try await Self.run(stage, exit: 2)
                    #expect(torn.out.contains("cannot read the symbol graph \(stage.root)/answers/out/package/M.symbols.json: "))
                    try stage.write("", to: "answers/unsaid")
                    let unsaid = try await Self.run(stage, exit: 2)
                    #expect(unsaid.out.contains("the output of the upstream's dump names no directory; see \(work)/logs/upstream.log"))
                }
            #endif
        }
    }
#endif
