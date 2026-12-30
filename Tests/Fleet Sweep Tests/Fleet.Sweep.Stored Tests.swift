#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Testing

    @Suite struct `Fleet.Sweep.Stored Tests` {
        typealias Node = Fleet.Composition.Plan.Node

        static let origin = Sweep.Result.Origin(run: "run/1", at: "2026-12-24T10:00:00Z")

        static func graph(app: Swift.String = "a", core: Swift.String = "c", base: Swift.String = "b") -> [Swift.String: Node] {
            [
                "app": .init(name: "app", kind: nil, files: 1, dependencies: ["core"], content: app, outside: ["swiftlang/swift-syntax"]),
                "core": .init(name: "core", kind: nil, files: 1, dependencies: ["base"], content: core),
                "base": .init(name: "base", kind: nil, files: 1, dependencies: [], content: base),
            ]
        }

        static func result(_ state: Sweep.State, passed: Swift.Int = 3, detail: Swift.String = "its tests pass") throws -> Sweep.Result {
            var result = try Sweep.Result(
                json: JSON.parse(#"{"name":"app","owner":"stack","state":"\#(state)","detail":"\#(detail)","part":"macos-1","tests":3,"passed":\#(passed)}"#)
            )
            result.measurement = Fleet.Sweep.Subject("app", in: graph())?
                .measurement(resolved: ["swiftlang/swift-syntax": "604"], compiler: "swift 6.4.4", machine: "macos27 1", check: "macos debug tests:1")
            return result
        }

        static func found(
            _ stored: Fleet.Sweep.Stored,
            graph: [Swift.String: Node] = graph(),
            newest: Swift.String = "604",
            compiler: Swift.String = "swift 6.4.4",
            machine: Swift.String = "macos27 1",
            check: Swift.String = "macos debug tests:1"
        ) -> Sweep.Result? {
            stored.result(of: "app", owner: "stack", in: graph, newest: ["swiftlang/swift-syntax": newest], compiler: compiler, machine: machine, check: check)
        }

        static func stored(_ results: [Sweep.Result]) -> Fleet.Sweep.Stored {
            var stored = Fleet.Sweep.Stored()
            for result in results { _ = stored.keep([result], origin: origin) }
            return stored
        }

        @Test func `a pass and a failure are reused while nothing they were measured on has changed, with their run and date`() throws {
            for state in [Sweep.State.green, .red] {
                let stored = Self.stored([try Self.result(state)])
                #expect(Self.found(stored)?.state == state)
                #expect(Self.found(stored)?.origin == Self.origin)
                #expect(try Fleet.Sweep.Stored(json: stored.json) == stored)
                #expect(try Fleet.Sweep.Stored(json: JSON.parse(stored.text)) == stored)
            }
        }

        @Test func `a change in any part of the key asks for a new run, one in a package far beneath included`() throws {
            let stored = Self.stored([try Self.result(.green)])
            #expect(Self.found(stored, graph: Self.graph(app: "a2")) == nil)
            #expect(Self.found(stored, graph: Self.graph(core: "c2")) == nil)
            #expect(Self.found(stored, graph: Self.graph(base: "b2")) == nil)
            #expect(Self.found(stored, newest: "605") == nil)
            #expect(Self.found(stored, compiler: "swift 6.4.5") == nil)
            #expect(Self.found(stored, machine: "macos27 2") == nil)
            #expect(Self.found(stored, check: "macos debug tests:2") == nil)
            #expect(Self.found(stored, check: "macos release tests:1") == nil)
        }

        @Test func `a package that newly names another from outside, or a new dependency, asks for a new run`() throws {
            let stored = Self.stored([try Self.result(.green)])
            var graph = Self.graph()
            graph["core"]?.outside = ["apple/swift-nio"]
            #expect(Self.found(stored, graph: graph) == nil)
            graph = Self.graph()
            graph["core"]?.dependencies = []
            #expect(Self.found(stored, graph: graph) == nil)
        }

        @Test func `what did not run, did not build, proves nothing or has no key is never reused`() throws {
            for state in [Sweep.State.notrun, .notbuilt, .excepted, .empty, .offplatform] {
                #expect(Self.found(Self.stored([try Self.result(state)])) == nil, "\(state)")
            }
            #expect(Self.found(Self.stored([try Self.result(.green, passed: 2)])) == nil)
            var bare = try Self.result(.green)
            bare.measurement = nil
            #expect(Self.found(Self.stored([bare])) == nil)
        }

        @Test func `two outcomes with one key are named as a difference, and neither is reused`() throws {
            var stored = Self.stored([try Self.result(.green)])
            let differences = stored.keep([try Self.result(.red)], origin: .init(run: "run/2", at: "2026-12-25T10:00:00Z"))
            #expect(differences.count == 1)
            #expect(differences.first?.contains("run/1") == true && differences.first?.contains("run/2") == true)
            #expect(Self.found(stored) == nil)
        }

        @Test func `a reused result is not kept again, so its origin stays`() throws {
            var stored = Self.stored([try Self.result(.green)])
            let reused = try #require(Self.found(stored))
            #expect(stored.keep([reused], origin: .init(run: "run/2", at: "2026-12-25T10:00:00Z")).isEmpty)
            #expect(Self.found(stored)?.origin == Self.origin)
        }

        @Test func `a package that returns to an earlier content finds its earlier result`() throws {
            var later = try Self.result(.red)
            later.measurement = Fleet.Sweep.Subject("app", in: Self.graph(app: "a2"))?
                .measurement(resolved: ["swiftlang/swift-syntax": "604"], compiler: "swift 6.4.4", machine: "macos27 1", check: "macos debug tests:1")
            let stored = Self.stored([try Self.result(.green), later])
            #expect(Self.found(stored)?.state == .green)
            #expect(Self.found(stored, graph: Self.graph(app: "a2"))?.state == .red)
        }
    }

    extension `Fleet.Sweep.Stored Tests` {
        @Test func `a file without results stores none, and its text is in order of the repositories`() throws {
            #expect(try Fleet.Sweep.Stored(json: JSON.parse("{}")) == .init())
            let green = try Self.result(.green)
            let stored = Fleet.Sweep.Stored(["b/app": [green], "a/app": [green, green]])
            #expect(try stored.text == "{\"results\":[\n" + Swift.Array(repeating: green.json.serialize(), count: 3).joined(separator: "\n,\n") + "\n]}\n")
        }

        @Test func `a package outside the graph has no result, and one that outside packages left unresolved only on request`() throws {
            var unresolved = try Self.result(.green)
            unresolved.measurement = Fleet.Sweep.Subject("app", in: Self.graph())?
                .measurement(resolved: ["swiftlang/swift-syntax": "unresolved"], compiler: "c", machine: "m", check: "k")
            let stored = Fleet.Sweep.Stored(["stack/app": [unresolved]])
            func found(_ name: Swift.String, unresolved: Swift.Bool) -> Sweep.Result? {
                stored.result(of: name, owner: "stack", in: Self.graph(), newest: [:], unresolved: unresolved, compiler: "c", machine: "m", check: "k")
            }
            #expect(found("app", unresolved: true) != nil)
            #expect(found("app", unresolved: false) == nil)
            #expect(found("gone", unresolved: true) == nil)
        }

        @Test func `a result that proves nothing is passed over for an earlier one`() throws {
            var bare = try Self.result(.green)
            bare.measurement = nil
            let stored = Fleet.Sweep.Stored(["stack/app": [try Self.result(.green), bare, try Self.result(.notrun)]])
            #expect(Self.found(stored)?.state == .green)
        }

        @Test func `a difference with a result of unknown origin is named too, and only four results stay`() throws {
            var stored = Fleet.Sweep.Stored(["stack/app": [try Self.result(.green)]])
            let differences = stored.keep([try Self.result(.red)], origin: Self.origin)
            #expect(differences.first?.contains("was green in an unnamed run with") == true)
            var many = Fleet.Sweep.Stored()
            for index in 0..<6 {
                var result = try Self.result(.green)
                result.measurement = Fleet.Sweep.Subject("app", in: Self.graph(app: "a\(index)"))?
                    .measurement(resolved: ["swiftlang/swift-syntax": "604"], compiler: "c", machine: "m", check: "k")
                #expect(many.keep([result], origin: Self.origin).isEmpty)
            }
            #expect(many.results["stack/app"]?.count == 4)
        }

        @Test func `the packages from outside are read by name, the last of two and none without a version`() {
            #expect(Fleet.Sweep.Stored.outside("a/b@1 a/b@2 c@d@3 e") == ["a/b": "2", "c@d": "3"])
        }
    }

    extension `Fleet.Sweep.Stored Tests` {
        @Test func `a reused result has the new head and part, and says where it was measured`() throws {
            let head = try #require(Git.Object.ID(rawValue: Swift.String(repeating: "a", count: 40)))
            var result = try Self.result(.green)
            result.reuse(at: head, in: "linux-2")
            #expect(result.detail == "its tests pass")
            result.origin = Self.origin
            result.reuse(at: head, in: "linux-3")
            #expect(result.sha == head)
            #expect(result.part == "linux-3")
            #expect(result.detail == "its tests pass (reused from run/1 of 2026-12-24T10:00:00Z: nothing it was measured on has changed)")
        }
    }

    extension `Fleet.Sweep.Stored Tests` {
        @Test func `the results are written in order of the repositories`() throws {
            var (first, last) = (try Self.result(.green), try Self.result(.green))
            first.owner = "a"
            last.owner = "z"
            let stored = Fleet.Sweep.Stored(["z/app": [last], "a/app": [first]])
            #expect(try stored.json["results"].array?.map { Swift.String($0["owner"]) } == ["a", "z"])
        }
    }
#endif
