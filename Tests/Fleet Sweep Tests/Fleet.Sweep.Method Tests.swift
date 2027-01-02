#if Command
    import Fleet
    import Testing

    @testable import Fleet_Composition
    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Method Tests` {
        static let files = [
            "Sources/Fleet Command/Fleet.Application.Sweep.Part.Run.swift", "Sources/Fleet Command/Fleet.Application.Sweep.Package.Run.swift",
            "Sources/Fleet Command/Fleet.Application.Allocations.swift", "Sources/Fleet Command/Fleet.Application.Hops.swift",
            "Sources/Fleet Command/Fleet.Application.Hidden.swift", "Sources/Fleet Command/Fleet.CI.Command.swift",
            "Sources/Fleet Composition/Fleet.Composition.Log.swift", "Sources/Fleet Composition/Fleet.Composition.Workspace.swift",
            "Sources/Fleet Sweep/Fleet.Sweep.Proof.swift", "Sources/Rule Linter Rule Byte/Lint.Byte.swift",
            "Sources/Fleet Command/Fleet.Application.Secrets.swift", "Sources/Fleet Sweep/Fleet.Sweep.Method.revision.swift",
            "Sources/Fleet Command/Fleet.Application.Sweep.Reports.swift", "Sources/Fleet Readme/Fleet.Readme.swift",
            "Sources/Fleet Command/Fleet.Application.Coverage.swift", "Sources/Fleet Command/Fleet.Application.Conformances.swift",
            "Sources/Fleet Laws/Fleet.Laws.swift", "Sources/Fleet Standard/Fleet.Standard.swift",
        ]

        static func moved(by file: Swift.String) -> [Fleet.Sweep.Method] {
            func listing(_ changed: Swift.String?) -> Swift.String {
                files.map { "100644 blob \($0 == changed ? "b" : "a")\t\($0)\n" }.joined()
            }
            return Fleet.Sweep.Method.allCases.filter { $0.version(listing: listing(nil), revisions: [:]) != $0.version(listing: listing(file), revisions: [:]) }
        }

        @Test(
            arguments: [
                (files[0], [Fleet.Sweep.Method]()), (files[1], []), (files[2], [.allocations, .hops, .hidden, .secrets, .coverage, .conformances, .laws]), (files[3], [.hops]),
                (files[4], [.hidden]), (files[5], [.validate]), (files[6], []), (files[7], []), (files[8], []), (files[9], []),
                (files[10], [.secrets]), (files[11], []),
                (files[12], [.interface, .readme, .coverage, .conformances, .laws]), (files[13], [.readme]), (files[14], [.hidden, .secrets, .coverage, .laws]),
                (files[15], [.conformances]), (files[16], [.readme, .laws]), (files[17], [.readme]),
            ]
        )
        func `a file of rule moves the version of the checks it decides, and of no other`(_ file: Swift.String, _ methods: [Fleet.Sweep.Method]) {
            #expect(Self.moved(by: file) == methods)
        }

        @Test func `a check's version holds its own revision and no other check's`() {
            for method in [Fleet.Sweep.Method.tests, .package, .standard] {
                let title = "rule \(method.rawValue) \(method.revision)"
                #expect(method.version(listing: "", revisions: [:]) == "\(method.rawValue):\(Fleet.Sweep.Lint.Identity.digest(listing: "", title: title) { _ in true })")
            }
        }

        @Test func `a subject is its content, all that is beneath it, and the packages from outside that any of it names`() {
            let nodes: [Fleet.Composition.Plan.Node] = [
                .init(name: "app", kind: nil, files: 1, dependencies: ["core"], content: "a", nested: ["bench"], outside: []),
                .init(name: "core", kind: nil, files: 1, dependencies: ["base"], content: "c", nested: ["app"], outside: ["swiftlang/swift-syntax"]),
                .init(name: "base", kind: nil, files: 1, dependencies: ["core"], content: "b"),
                .init(name: "bench", kind: nil, files: 1, dependencies: [], content: "d", outside: ["apple/swift-nio"]),
                .init(name: "beside", kind: nil, files: 1, dependencies: ["app"], content: "e", outside: ["apple/swift-log"]),
            ]
            let graph = Swift.Dictionary(nodes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            let subject = Fleet.Sweep.Subject("app", in: graph)
            #expect(subject?.content == "a")
            #expect(subject?.beneath == ["core": "c", "base": "b", "bench": "d"])
            #expect(subject?.outside == ["apple/swift-nio", "swiftlang/swift-syntax"])
            #expect(Fleet.Sweep.Subject("missing", in: graph) == nil)
        }
    }

    extension `Fleet.Sweep.Method Tests` {
        @Test func `every check has a revision, counted from one`() {
            #expect(Fleet.Sweep.Method.allCases.allSatisfy { $0.revision > 0 })
        }

        @Test func `a new revision of a package moves the version of the checks that read with it, and of no other`() {
            func moved(_ package: Swift.String) -> [Fleet.Sweep.Method] {
                Fleet.Sweep.Method.allCases.filter { $0.version(listing: "", revisions: [package: "a"]) != $0.version(listing: "", revisions: [package: "b"]) }
            }
            #expect(moved("markdown") == [.readme, .laws])
            #expect(moved("compiler") == [.interface, .readme, .laws])
            #expect(moved("dwarf") == [.allocations, .hops, .hidden, .secrets, .readme, .coverage, .conformances, .laws])
            #expect(moved("none").isEmpty)
        }
    }
#endif
