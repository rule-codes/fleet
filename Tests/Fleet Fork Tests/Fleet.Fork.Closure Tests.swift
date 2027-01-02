#if Command
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Fork

    @Suite(.instance) struct `Fleet.Fork.Closure Tests` {
        typealias Closure = Fleet.Fork.Closure
        typealias Upstream = Closure.Upstream

        static let mit = """
            Permission is hereby granted, free of charge, to any person obtaining a copy of this software.
            The above copyright notice and this permission notice shall be included in all copies.
            """

        static let root = """
            // swift-tools-version: 6.0
            import PackageDescription

            let package = Package(
              name: "root",
              dependencies: [
                .package(url: "https://github.com/outside/a", from: "1.0.0"),
                // .package(url: "https://github.com/outside/commented", from: "1.0.0"),
                .package(url: "https://github.com/swiftlang/swift-syntax", "509.0.0"..<"605.0.0"),
              ],
              targets: [
                .target(name: "Root", dependencies: [.product(name: "A", package: "a")]),
                .macro(name: "RootMacros", dependencies: [.product(name: "SwiftSyntaxMacros", package: "swift-syntax")]),
                .testTarget(name: "RootTests", dependencies: ["Root", .target(name: "Root")]),
              ]
            )

            #if !os(WASI)
              package.dependencies.append(
                .package(url: "https://github.com/outside/b.git", from: "0.2.0")
              )
              package.targets.append(
                .testTarget(name: "RootMacroTests", dependencies: [.product(name: "B", package: "b")])
              )
            #endif
            """

        static func package(
            _ name: Swift.String,
            library: [Swift.String] = [],
            tests: [Swift.String] = [],
            _ sources: Swift.String...
        ) -> Closure.Package {
            func products(_ names: [Swift.String]) -> Swift.String {
                names.map { ".product(name: \"\($0.uppercased())\", package: \"\($0)\")" }.joined(separator: ", ")
            }
            let packages = (library + tests).map { ".package(url: \"https://github.com/outside/\($0)\", from: \"1.0.0\")" }
            let target = name.uppercased()
            let manifest = """
                let package = Package(
                  name: "\(name)",
                  dependencies: [\(packages.joined(separator: ", "))],
                  targets: [
                    .target(name: "\(target)", dependencies: [\(products(library))]),
                    .testTarget(name: "\(target)Tests", dependencies: ["\(target)", \(products(tests))]),
                  ]
                )
                """
            var files: [Swift.String: Swift.String] = [:]
            for (index, text) in sources.enumerated() { files["Sources/\(target)/File\(index).swift"] = text }
            return .init(manifest: manifest, files: files)
        }

        static func closure(
            noticed: [Swift.String] = [],
            forked: Swift.Set<Swift.String> = [],
            _ packages: [Swift.String: Closure.Package]
        ) throws -> Closure {
            Closure(
                upstream: try #require(Upstream("outside/root")),
                noticed: Swift.Set(noticed.compactMap(Upstream.init)),
                package: { packages[$0.name] },
                fork: { forked.contains($0.name) ? $0.fork : nil }
            )
        }

        static func standing(of name: Swift.String, in closure: Closure) -> Closure.Standing? {
            closure.entries.first { $0.upstream.name == name }?.standing
        }

        @Test func `an upstream is read from owner and name, an address or an SSH address`() throws {
            let short = try #require(Upstream("pointfreeco/swift-dependencies"))
            #expect(short.address == "https://github.com/pointfreeco/swift-dependencies")
            #expect(short.fork == "rule-forks/pointfreeco-swift-dependencies")
            #expect(Upstream("https://github.com/pointfreeco/swift-dependencies.git/") == short)
            #expect(Upstream("git@github.com:PointFree/Swift-Dependencies.git")?.repository.description == "PointFree/Swift-Dependencies")
            #expect(Upstream("swift-dependencies") == nil)
        }

        @Test func `a new fork keeps the owner in its name, unless Apple owns the upstream or its licence is BSD-3`() throws {
            let bsd = "Redistributions of source\n  code must retain this notice.\nRedistributions in binary form must reproduce it.\nNeither the name\nof the owner may be used."
            let apple = try #require(Upstream("apple/swift-nio"))
            let other = try #require(Upstream("outside/box"))
            #expect(apple.fork == "rule-forks/swift-nio")
            #expect(try #require(Upstream("swiftlang/swift-subprocess")).fork == "rule-forks/swiftlang-swift-subprocess")
            #expect(other.fork(under: "MIT License") == "rule-forks/outside-box")
            #expect(other.fork(under: "Redistributions of source code must retain this notice.") == "rule-forks/outside-box")
            #expect(other.fork(under: bsd) == "rule-forks/box")
            var a = Self.package("a", "")
            a.licence = bsd
            let closure = try Self.closure(["root": Self.package("root", library: ["a"], "@_exported import A"), "a": a])
            #expect(closure.report.contains("outside/a: to fork as rule-forks/a:"))
        }

        @Test func `a package to fork whose licence rules it out is named, and the upstream then does not qualify`() throws {
            let mozilla = "Mozilla Public License Version 2.0\n1.12. GNU General Public License, Version 2.0"
            for (licence, isOut) in [(mozilla, true), ("GNU GENERAL PUBLIC LICENSE\nVersion 3", true), (Self.mit, false)] {
                var a = Self.package("a", "")
                a.licence = licence
                let closure = try Self.closure(["root": Self.package("root", library: ["a"], "@_exported import A"), "a": a])
                #expect(closure.wanted.map(\.upstream.name) == ["a"])
                #expect(closure.report.contains("outside/root does not qualify: its users can notice outside/a") == isOut)
                #expect(closure.report.contains("outside/a: may not be forked") == isOut)
                let forked = try Self.closure(forked: ["a"], ["root": Self.package("root", library: ["a"], "@_exported import A"), "a": a])
                #expect(forked.wanted.isEmpty)
                let inner = try Self.closure(["root": Self.package("root", library: ["a"], "internal import A"), "a": a])
                #expect(!inner.report.contains("does not qualify"))
            }
        }

        @Test(arguments: ["apple-swift-nio", "swift-nio"])
        func `a fork is found by the upstream it states, whatever its name`(name: Swift.String) throws {
            let inventory = Fleet.Inventory(rows: [
                .init(repository: .init(owner: "rule-forks", name: name), kind: "fork", upstream: "https://github.com/apple/swift-nio"),
                .init(repository: .init(owner: "rule-forks", name: "old"), archived: true, kind: "fork", upstream: "https://github.com/outside/old"),
                .init(repository: .init(owner: "rule-codes", name: "box"), kind: "atom", upstream: "https://github.com/outside/box"),
            ])
            #expect(Closure.forks(in: inventory) == [try #require(Upstream("apple/swift-nio")): "rule-forks/\(name)"])
        }

        @Test func `a manifest's dependencies are read with what needs them, comments left out`() {
            let edges = Closure.edges(in: Self.root)
            #expect(edges.map(\.upstream.repository.description) == ["outside/a", "swiftlang/swift-syntax", "outside/b"])
            #expect(edges.map(\.need) == [.library, .library, .tests])
        }

        @Test(arguments: [
            ("@_exported import A", "re-exports it"),
            ("public import A", "imports it publicly"),
            ("import A\npublic func f(_ value: [Seen]) {}", "has its Seen in the public API"),
            ("import A\npublic struct S { public var value: Seen? }", "has its Seen in the public API"),
            ("import A\npublic let value = Seen()", "has its Seen in the public API"),
            ("import A\npublic protocol P { func f() -> Seen }", "has its Seen in the public API"),
            ("import A\npublic enum E { case one(Seen) }", "has its Seen in the public API"),
            ("import A\npublic struct S {}\nextension S: Seen {}", "has its Seen in the public API"),
            ("import A\nextension Seen { public func f() {} }", "has its Seen in the public API"),
            ("import A\npublic typealias Mine = A.Seen", "has its A in the public API"),
            ("#if canImport(A)\nimport A\npublic func f() -> Seen { Seen() }\n#endif", "has its Seen in the public API"),
        ])
        func `a package that users can notice is to fork, and the sign is named`(source: Swift.String, sign: Swift.String) throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a"], source), "a": Self.package("a", "public struct Seen {}"),
            ])
            #expect(closure.wanted.map(\.upstream.name) == ["a"])
            #expect(closure.entries.map(\.use.words) == ["outside/root \(sign)"])
        }

        @Test(arguments: [
            "import A\npublic func f() { _ = Seen() }",
            "import A\nfunc f(_ value: Seen) {}",
            "import A\npublic struct S { private let value: Seen }",
            "import A\nstruct S {}\nextension S: Seen {}",
            "import A\n@_spi(Internals) public func f(_ value: Seen) {}",
            "import A\npublic struct Seen {}\npublic func f(_ value: Seen) {}",
            "internal import A\npublic func f() {}",
            "",
        ])
        func `a package that only the own code uses is to take out`(source: Swift.String) throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a"], source),
                "a": Self.package("a", library: ["c"], "@_exported import C\npublic struct Seen {}"), "c": Self.package("c", ""),
            ])
            #expect(closure.entries.map(\.upstream.name) == ["a"])
            #expect(closure.entries.map(\.standing) == [.removed])
            #expect(closure.wanted.isEmpty)
        }

        @Test func `a package whose behaviour is stated to reach users is to fork`() throws {
            let packages = [
                "root": Self.package("root", library: ["a"], "import A"), "a": Self.package("a", "public func report() {}"),
            ]
            #expect(try Self.closure(packages).wanted.isEmpty)
            #expect(try Self.closure(noticed: ["outside/a"], packages).wanted.map(\.upstream.name) == ["a"])
        }

        @Test func `a type that a package re-exports from another counts as its own`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a"], "import A\npublic func f() -> Deep {}"),
                "a": Self.package("a", library: ["c"], "@_exported import C"), "c": Self.package("c", "public struct Deep {}"),
            ])
            #expect(closure.wanted.map(\.upstream.name) == ["c", "a"])
        }

        @Test func `a package that only the tests use stays the original`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", tests: ["b"], ""), "b": Self.package("b", library: ["c"], "@_exported import C"),
                "c": Self.package("c", ""),
            ])
            #expect(closure.entries.map(\.standing) == [.original])
            #expect(closure.wanted.isEmpty)
        }

        @Test func `a package of the tests that brings in the original of a fork is forked too, with what its users notice`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a"], tests: ["b", "e"], "@_exported import A"), "a": Self.package("a", ""),
                "b": Self.package("b", library: ["c"], "@_exported import C"),
                "c": Self.package("c", library: ["a"], "@_exported import A"), "e": Self.package("e", ""),
            ])
            #expect(closure.wanted.map(\.upstream.name) == ["a", "c", "b"])
            #expect(Self.standing(of: "e", in: closure) == .original)
            #expect(closure.report.contains("only the tests of outside/root use it, and it brings in outside/a"))
        }

        @Test func `the tests use the fork of a package where there is one, and what brings in its original is forked too`() throws {
            let closure = try Self.closure(
                forked: ["b"],
                [
                    "root": Self.package("root", tests: ["e", "c", "b"], ""), "b": Self.package("b", ""),
                    "c": Self.package("c", library: ["b"], "@_exported import B"), "e": Self.package("e", ""),
                ]
            )
            #expect(Self.standing(of: "b", in: closure) == .forked("rule-forks/outside-b"))
            #expect(closure.wanted.map(\.upstream.name) == ["c"])
            #expect(Self.standing(of: "e", in: closure) == .original)
        }

        @Test func `a package of the tests that has a fork, and brings in the original of one, is taken as its fork`() throws {
            let closure = try Self.closure(
                forked: ["b", "c"],
                [
                    "root": Self.package("root", tests: ["c", "b"], ""), "b": Self.package("b", ""),
                    "c": Self.package("c", library: ["b"], "@_exported import B"),
                ]
            )
            #expect(Self.standing(of: "c", in: closure) == .forked("rule-forks/outside-c"))
            #expect(closure.wanted.isEmpty)
        }

        @Test func `a package of the tests that brings in only what is taken out stays the original`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a"], tests: ["b"], "import A"), "a": Self.package("a", ""),
                "b": Self.package("b", library: ["a"], "@_exported import A"),
            ])
            #expect(Self.standing(of: "a", in: closure) == .removed)
            #expect(Self.standing(of: "b", in: closure) == .original)
        }

        @Test func `the strongest use of a package counts, and it stands before what needs it`() throws {
            let closure = try Self.closure(
                forked: ["c"],
                [
                    "root": Self.package("root", library: ["c", "a"], "import C\n@_exported import A"),
                    "a": Self.package("a", library: ["c", "d"], "@_exported import C\n@_exported import D"),
                    "c": Self.package("c", library: ["d"], "@_exported import D"), "d": Self.package("d", ""),
                ]
            )
            #expect(closure.entries.map(\.upstream.name) == ["d", "c", "a"])
            #expect(Self.standing(of: "c", in: closure) == .forked("rule-forks/outside-c"))
            #expect(closure.wanted.map(\.upstream.name) == ["d", "a"])
        }

        @Test func `a package rule.codes never forks is not wanted, and one that cannot be read is not judged`() throws {
            let closure = try Self.closure(["root": .init(manifest: Self.root, files: ["Sources/Root/File.swift": "@_exported import A"])])
            #expect(closure.entries.map(\.upstream.name) == ["a", "swift-syntax", "b"])
            #expect(closure.entries.map(\.standing) == [.unread, .replaced("coupled to the toolchain"), .unread])
            #expect(
                closure.report.hasSuffix(
                    "3 packages beneath outside/root: 0 to fork, 0 forked, 0 to take out, 0 original in tests, 0 kept as the original, 1 not forked, 2 not judged"
                )
            )
        }

        static func manifest(_ name: Swift.String, _ dependencies: [Swift.String]) -> Closure.Package {
            let packages = dependencies.map { ".package(url: \"https://github.com/\($0)\", from: \"1.0.0\")" }.joined(separator: ", ")
            let names = dependencies.map { Swift.String($0.split(separator: "/")[1]) }
            let products = names.map { ".product(name: \"\($0)\", package: \"\($0)\")" }.joined(separator: ", ")
            let sources = names.map { "public import \($0.replacing("-", with: "_"))\n" }.joined()
            return .init(
                manifest: "let package = Package(name: \"\(name)\", dependencies: [\(packages)], targets: [.target(name: \"\(name)\", dependencies: [\(products)])])",
                files: ["Sources/\(name)/File.swift": sources + "public struct Value {}\n"]
            )
        }

        static func apple(_ packages: [Swift.String: [Swift.String]], forked: Swift.Set<Swift.String>) throws -> Closure {
            Closure(
                upstream: try #require(Upstream("outside/root")),
                package: { node in packages[node.repository.description].map { Self.manifest(node.name, $0) } },
                fork: { forked.contains($0.repository.description) ? $0.fork : nil }
            )
        }

        @Test func `a package whose fork would only keep its code stays the original, with what it brings in`() throws {
            let closure = try Self.apple(
                [
                    "outside/root": ["apple/swift-certificates", "apple/swift-asn1", "apple/swift-nio"],
                    "apple/swift-certificates": ["apple/swift-crypto", "apple/swift-asn1"], "apple/swift-crypto": ["apple/swift-asn1"],
                    "apple/swift-asn1": [], "apple/swift-nio": [],
                ],
                forked: ["apple/swift-asn1", "apple/swift-nio"]
            )
            #expect(Self.standing(of: "swift-certificates", in: closure) == Closure.kept["apple/swift-certificates"].map(Closure.Standing.kept))
            #expect(Self.standing(of: "swift-asn1", in: closure) == .kept("which apple/swift-certificates brings in"))
            #expect(Self.standing(of: "swift-nio", in: closure) == .forked("rule-forks/swift-nio"))
            #expect(Self.standing(of: "swift-crypto", in: closure) == nil)
            #expect(closure.wanted.isEmpty)
            #expect(closure.report.contains("2 kept as the original"))
        }

        @Test func `such a package is to fork when it brings in the original of a package that is taken as a fork`() throws {
            let closure = try Self.apple(
                [
                    "outside/root": ["apple/swift-crypto", "outside/other"], "outside/other": ["apple/swift-asn1"],
                    "apple/swift-crypto": ["apple/swift-asn1"], "apple/swift-asn1": [],
                ],
                forked: ["apple/swift-asn1", "outside/other"]
            )
            #expect(Self.standing(of: "swift-crypto", in: closure) == .wanted)
            #expect(Self.standing(of: "swift-asn1", in: closure) == .forked("rule-forks/swift-asn1"))
            #expect(closure.report.contains("it brings in apple/swift-asn1, which is taken as a fork"))
        }

        @Test func `a package that is no longer kept counts as a fork, with what it brings in, for the others that are kept`() throws {
            let (crypto, certificates) = ("apple/swift-crypto", "apple/swift-certificates")
            let through = try Self.apple(
                ["outside/root": [crypto, certificates, "outside/other"], "outside/other": ["outside/z"], crypto: ["outside/z"], certificates: [crypto], "outside/z": []],
                forked: ["outside/z", "outside/other"]
            )
            #expect(Self.standing(of: "swift-certificates", in: through) == .wanted)
            #expect(through.report.contains("and it brings in \(crypto), which is taken as a fork"))
            let beside = try Self.apple(
                [
                    "outside/root": [crypto, certificates, "outside/other"], "outside/other": ["outside/z"], crypto: ["outside/z", "outside/y"], certificates: ["outside/y"],
                    "outside/z": [], "outside/y": [],
                ],
                forked: ["outside/z", "outside/other"]
            )
            #expect(Self.standing(of: "swift-certificates", in: beside) == .wanted)
            #expect(beside.report.contains("and it brings in outside/y, which is taken as a fork"))
        }

        static func words(of name: Swift.String, in closure: Closure) -> Swift.String? { closure.entries.first { $0.upstream.name == name }?.use.words }

        @Test func `a package that two others show is noticed in each, also after its names were read`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a", "x"], "internal import A\n@_exported import X"), "a": Self.package("a", "public struct Seen {}"),
                "x": Self.package("x", library: ["a"], "import A\npublic func f(_ value: Seen) {}"),
            ])
            #expect(Self.words(of: "a", in: closure) == "outside/x has its Seen in the public API")
        }

        @Test func `what the forks beneath a package bring counts for the packages of its tests, also when it was settled before`() throws {
            let packages = [
                "root": Self.package("root", library: ["a", "x"], "@_exported import A\n@_exported import X"), "a": Self.package("a", library: ["d"], "@_exported import D"),
                "x": Self.package("x", library: ["a"], tests: ["t"], "@_exported import A"), "t": Self.package("t", library: ["d"], "@_exported import D"),
                "d": Self.package("d", ""),
            ]
            #expect(Self.words(of: "t", in: try Self.closure(packages)) == "only the tests of outside/x use it, and it brings in outside/d")
        }

        @Test func `a package that cannot be read is told by what links it`() throws {
            let closure = try Self.closure(["root": Self.package("root", library: ["a"], tests: ["b"], "")])
            #expect(closure.entries.map(\.use.words) == ["outside/root links it", "only the tests of outside/root use it"])
        }

        @Test func `a package of the tests that brings in the original of the fork itself is forked too`() throws {
            let closure = try Self.closure(["root": Self.package("root", tests: ["t"], ""), "t": Self.package("t", library: ["root"], "@_exported import ROOT")])
            #expect(Self.words(of: "t", in: closure) == "only the tests of outside/root use it, and it brings in outside/root")
        }

        @Test func `a fork that the tests use counts with what it brings in, and each package forked for them counts for the next`() throws {
            let beside = try Self.closure(
                forked: ["b"],
                [
                    "root": Self.package("root", tests: ["b", "c"], ""), "b": Self.package("b", library: ["d"], "@_exported import D"),
                    "c": Self.package("c", library: ["d"], "@_exported import D"), "d": Self.package("d", ""),
                ]
            )
            #expect(Self.words(of: "b", in: beside) == "only the tests of outside/root use it")
            #expect(Self.words(of: "c", in: beside) == "only the tests of outside/root use it, and it brings in outside/d")
            let after = try Self.closure([
                "root": Self.package("root", library: ["z"], tests: ["b", "c"], "@_exported import Z"), "z": Self.package("z", ""),
                "b": Self.package("b", library: ["z"], "internal import Z"), "c": Self.package("c", library: ["b"], "internal import B"),
            ])
            #expect(Self.words(of: "b", in: after) == "only the tests of outside/root use it, and it brings in outside/z")
            #expect(Self.words(of: "c", in: after) == "only the tests of outside/root use it, and it brings in outside/b")
        }

        @Test(arguments: ["https://github.com", "https://github.com/a", "a/b/c", "/b", "a/", "git@github.com", ""])
        func `a text that names no owner and repository is no upstream`(_ text: Swift.String) {
            #expect(Upstream(text) == nil)
        }

        @Test func `an address is read without the blanks and the slash around it`() {
            #expect(Upstream(" \n https://github.com/a/b.git/ \n")?.address == "https://github.com/a/b")
        }

        @Test func `a manifest's comments go, and what looks like one inside a text stays`() {
            #expect(Closure.uncommented("a /* b\n // c */ d // e\nf") == "a  d \nf")
            #expect(Closure.uncommented(#"url: "https://a/*b*/" // c"#) == #"url: "https://a/*b*/" "#)
            #expect(Closure.uncommented(#""a\"//b" /c"#) == #""a\"//b" /c"#)
            #expect(Closure.uncommented("a /* open") == "a ")
            #expect(Closure.uncommented(#""open \"#) == #""open \"#)
        }

        @Test func `a call is read up to the bracket that closes it, past brackets in texts, and one that is cut off is none`() {
            func calls(_ manifest: Swift.String) -> [[Swift.String]] { Closure.calls(in: manifest).map { [$0.name, Swift.String($0.arguments)] } }
            #expect(calls(#".target(name: "a)\")", f(1)), .package(x)"#) == [[".target(", #"name: "a)\")", f(1)"#], [".package(", "x"]])
            #expect(calls(".target(name: .package(y)") == [[".package(", "y"]])
            #expect(calls("Package(a)").isEmpty)
        }

        @Test func `the texts after a label are read, not those of a longer label or without quotes`() {
            func texts(_ arguments: Swift.String) -> [Swift.String] { Closure.literal(after: "name:", in: Swift.ArraySlice(arguments)) }
            #expect(texts(#"name: "a", rename: "b", name:  "c", name: d, name: "e"#) == ["a", "c", "e"])
        }

        @Test func `a dependency is also known by the name its line gives it`() {
            let manifest = #"""
                .package(name: "Kit", url: "https://github.com/outside/swift-kit", from: "1.0.0"), .package(url: "https://github.com/outside/swift-kit", from: "2.0.0"),
                .package(path: "../local"), .target(name: "A", dependencies: [.product(name: "Kit", package: "Kit")])
                """#
            let edges = Closure.edges(in: manifest)
            #expect(edges.map(\.upstream.name) == ["swift-kit"])
            #expect(edges.map(\.need) == [.library])
        }

        @Test func `the library of a package is what its targets hold, in the folders they state`() {
            let package = Closure.Package(
                manifest: """
                    .target(name: "A"), .target(name: "B", path: "./Code/B/"), .testTarget(name: "T", path: "Sources/T"), .plugin(name: "P"), .macro(name: name)
                    """,
                files: ["Sources/A/a.swift": "1", "Code/B/b.swift": "2", "Sources/T/t.swift": "3", "Sources/P/p.swift": "4", "Other/o.swift": "5", "": "6"]
            )
            #expect(package.library == ["Sources/A/a.swift": "1", "Code/B/b.swift": "2"])
            let root = Closure.Package(manifest: #".target(name: "A", path: "")"#, files: ["a.swift": "1"])
            #expect(root.library == ["a.swift": "1"])
        }

        @Test(arguments: [
            "@_implementationOnly import A\npublic func f(_ value: Seen) {}", "import A\nprint(Seen())", "import A\n#if canImport(A)\n#endif",
            "import A\npublic extension S { internal func f(_ value: Seen) {} }", "import A\ninfix operator +-+\n#sourceLocation(file: \"a\", line: 1)\nfunc f(_ value: Seen) {}",
        ])
        func `an import for the own code, a statement and a hidden member show nothing`(source: Swift.String) throws {
            let closure = try Self.closure(["root": Self.package("root", library: ["a"], source), "a": Self.package("a", "public struct Seen {}")])
            #expect(closure.wanted.isEmpty)
        }

        @Test(arguments: [
            "import A\npublic struct S {\n#if DEBUG\npublic var value: Seen\n#endif\n}", "import A\npublic extension S { func f(_ value: Seen) {} }",
            "import A\npublic struct S { @Seen public var value = 1 }",
        ])
        func `a member under a condition, one of a public extension and an attribute are shown`(source: Swift.String) throws {
            let closure = try Self.closure(["root": Self.package("root", library: ["a"], source), "a": Self.package("a", "public struct Seen {}")])
            #expect(closure.entries.map(\.use.words) == ["outside/root has its Seen in the public API"])
        }

        @Test func `the signs of every file count, and a public import stands before a name`() throws {
            let sources = ["import A\npublic func f(_ value: Seen) {}", "public import A"]
            let closure = try Self.closure(["root": Self.package("root", library: ["a"], sources[0], sources[1]), "a": Self.package("a", "public struct Seen {}")])
            #expect(closure.entries.map(\.use.words) == ["outside/root imports it publicly"])
        }

        @Test func `a package that takes the root again ends the search there`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["a"], "@_exported import A"), "a": Self.package("a", library: ["root"], "@_exported import ROOT"),
            ])
            #expect(closure.entries.map(\.upstream.name) == ["a"])
        }

        @Test func `what only the tests of a package of the tests use is no original that it brings in`() throws {
            let closure = try Self.closure(
                forked: ["c"],
                [
                    "root": Self.package("root", library: ["c"], tests: ["b"], "@_exported import C"), "b": Self.package("b", tests: ["c"], ""),
                    "c": Self.package("c", ""),
                ]
            )
            #expect(Self.standing(of: "b", in: closure) == .original)
        }

        @Test func `of two originals that a package of the tests brings in, the first by name is told`() throws {
            let closure = try Self.closure([
                "root": Self.package("root", library: ["d", "a"], tests: ["b"], "@_exported import A\n@_exported import D"), "a": Self.package("a", ""),
                "d": Self.package("d", ""), "b": Self.package("b", library: ["d", "a"], "@_exported import A\n@_exported import D"),
            ])
            #expect(closure.report.contains("outside/b: to fork as rule-forks/outside-b: only the tests of outside/root use it, and it brings in outside/a"))
        }

        @Test func `the uses of a package stand in the order of their strength`() throws {
            let (a, b) = (try #require(Upstream("o/a")), try #require(Upstream("o/b")))
            let uses: [Closure.Use] = [
                .tests(of: a), .inner(to: a), .tested(by: a, bringing: b), .brought(by: b, in: a), .noticed(in: a, sign: "s"), .bringing(b, in: a, sign: "s"),
            ]
            #expect(uses.map(\.strength) == [0, 1, 2, 3, 4, 5])
        }

        @Test func `a fork without an upstream is passed over, and of two forks of one upstream the first counts`() throws {
            let rows = [("a", nil), ("b", "https://github.com/o/x"), ("c", "https://github.com/o/x")].map { name, upstream in
                Fleet.Inventory.Row(repository: .init(owner: "rule-forks", name: name), kind: "fork", upstream: upstream)
            }
            #expect(Closure.forks(in: .init(rows: rows)) == [try #require(Upstream("o/x")): "rule-forks/b"])
        }
    }
#endif
