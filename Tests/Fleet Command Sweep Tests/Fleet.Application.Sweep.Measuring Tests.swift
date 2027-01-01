#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Testing

    @testable import Fleet_Command

    @Suite(.tested) struct `Fleet.Application.Sweep.Measuring Tests` {
        @Test(.tested) func `every prefix of a check names files of the rule that was built`() {
            let listing = Fleet.Application.Version.listing
            guard !listing.isEmpty else { return }
            for method in Fleet.Sweep.Method.allCases {
                for prefix in method.prefixes { #expect(listing.contains("\t\(prefix)"), "\(method): \(prefix)") }
            }
        }

        @Test(.tested) func `a nested test package and the packages from outside are read, and resolved to their revisions`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-measuring-tests", key: "", suffix: "")
            let fleet = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-measuring-"))"
            defer { Fleet.Application.Sweep.remove(fleet) }
            let manifests = [
                "app/Package.swift": #".package(url: "https://github.com/rule-codes/core.git", branch: "main"),"#,
                "app/Tests/Package.swift": #".package(url: "https://github.com/rule-codes/bench", branch: "main"), .package(url: "https://github.com/swiftlang/Swift-Syntax.git", from: "1.0.0"),"#,
                "core/Package.swift": #"// "https://swift.org/a/b""#,
                "bench/Package.swift": "",
                "checkouts/Swift-Syntax/Package.swift": #".package(url: "https://github.com/apple/deep", from: "1.0.0"), .package(url: "https://github.com/apple/unused", from: "1.0.0")"#,
            ]
            for (file, text) in manifests {
                try Fleet.Application.Compose.make("\(fleet)/\(file.dropLast("/Package.swift".count))")
                try Fleet.Application.Compose.write(text, at: "\(fleet)/\(file)")
            }
            try Fleet.Application.Compose.write(
                #"""
                {"pins":[{"identity":"swift-syntax","location":"https://github.com/swiftlang/Swift-Syntax.git","state":{"revision":"000000000000000000000000000000000000000a"}},
                {"identity":"deep","location":"https://github.com/apple/deep","state":{"revision":"000000000000000000000000000000000000000b"}},
                {"identity":"beside","location":"https://github.com/apple/beside","state":{"revision":"000000000000000000000000000000000000000c"}}]}
                """#,
                at: "\(fleet)/app/Package.resolved"
            )
            let nodes = try await Fleet.Application.Sweep.Graph.nodes(fleet: fleet, heads: ["app": .init(sha: "1"), "core": .init(sha: "2"), "bench": .init(sha: "3")], inventory: .init(rows: []))
            let app = nodes.first { $0.name == "app" }
            #expect(app?.dependencies == ["core"])
            #expect(app?.nested == ["bench"])
            #expect(app?.outside == ["swiftlang/swift-syntax"])
            let resolved = Fleet.Application.Sweep.Measuring.resolved(app?.outside ?? [], roots: ["\(fleet)/app"], checkouts: "\(fleet)/checkouts")
            #expect(resolved == ["swiftlang/swift-syntax": "000000000000000000000000000000000000000a", "apple/deep": "000000000000000000000000000000000000000b"])
            #expect(Fleet.Application.Sweep.Measuring.resolved(["apple/none"], roots: ["\(fleet)/app"], checkouts: fleet) == ["apple/none": "unresolved"])
        }

        typealias Measuring = Fleet.Application.Sweep.Measuring

        @Test(.tested) func `a check names its settings, and the commit of rule where its files are not listed`() {
            #expect(Measuring.settings(platform: "linux", configuration: "debug", defaults: false, untraited: []) == ["linux", "debug"])
            #expect(Measuring.settings(platform: "linux", configuration: "release", defaults: true, untraited: ["b", "a"]) == ["linux", "release", "default-traits", "without-traits:a,b"])
            #expect(Measuring.check(.tests, ["linux"], listing: "") == "linux tests:commit \(Fleet.Application.Version.built)")
            #expect(Measuring.check(.tests, ["linux"], listing: "x") == "linux \(Fleet.Sweep.Method.tests.version(listing: "x", revisions: [:]))")
            #expect(Measuring.compiler(in: "a\nApple Swift version 6.4.4\nTarget: x") == "Apple Swift version 6.4.4")
            #expect(Measuring.compiler(in: "none").isEmpty)
        }

        @Test(.tested) func `a package is measured with what its roots resolved from outside, and one the graph lacks is not`() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-measuring-tests", key: "", suffix: "")
            let root = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-measuring-"))"
            defer { Fleet.Application.Sweep.remove(root) }
            for folder in ["torn", "app"] { try Fleet.Application.Compose.make("\(root)/\(folder)") }
            let sha = Swift.String(repeating: "a", count: 40)
            try Fleet.Application.Compose.write("torn", at: "\(root)/torn/Package.resolved")
            try Fleet.Application.Compose.write(
                #"{"pins":[{"identity":"log","location":"https://github.com/apple/log","state":{"revision":"\#(sha)"}}]}"#,
                at: "\(root)/app/Package.resolved"
            )
            let node = Fleet.Composition.Plan.Node(name: "app", kind: nil, files: 1, dependencies: [], content: "c", outside: ["apple/log", "nameless"])
            let measuring = Measuring(graph: ["app": node], version: "swift version 6.4.4", machine: "image")
            func outside(_ roots: [Swift.String]) -> Swift.String? { measuring.measurement(of: "app", check: "k", roots: roots.map { "\(root)/\($0)" }, checkouts: root)?.outside }
            #expect(outside(["none", "torn", "app", "a\0b"]) == "apple/log@\(sha)")
            #expect(outside(["none"]) == "apple/log@unresolved")
            #expect(measuring.measurement(of: "other", check: "k", roots: [], checkouts: root) == nil)
        }
    }
#endif
