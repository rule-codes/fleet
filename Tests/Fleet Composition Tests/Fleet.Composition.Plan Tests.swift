#if Command
    import Fleet
    import Git
    import JSON
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Composition

    @Suite(.instance) struct `Fleet.Composition.Plan Tests` {
        typealias Plan = Fleet.Composition.Plan

        static func node(_ name: Swift.String, _ files: Swift.Int = 1, on dependencies: [Swift.String] = [], outside: [Swift.String] = []) -> Plan.Node {
            .init(name: name, kind: nil, files: files, dependencies: dependencies, outside: outside)
        }

        static func division(_ nodes: [Plan.Node]) -> Plan.Division {
            .init(nodes: .init(uniqueKeysWithValues: nodes.map { ($0.name, $0) }))
        }

        @Test func `numbers of files past the largest number weigh the most there is`() {
            let division = Self.division([Self.node("a", .max), Self.node("b", .max), Self.node("low", .min), Self.node("lower", .min)])
            #expect(division.weight(of: ["a", "b"]) == .max)
            #expect(division.weight(of: ["low", "lower"]) < 0)
            let plan = Plan(nodes: [Self.node("a", .max), Self.node("b", .max)], budget: 40, prefix: "p")
            #expect(plan.parts.map(\.tested) == [["a", "b"]])
            #expect(plan.parts.map(\.files) == [.max])
        }

        @Test func `a heavy repository stands alone, and a late one only when it passes the budget`() {
            let nodes = [Self.node("a"), Self.node("b"), Self.node("c"), Self.node("d", 100)]
            func parts(heavy: Swift.Set<Swift.String> = [], late: Swift.Set<Swift.String> = []) -> [[Swift.String]] {
                Plan(nodes: nodes, budget: 60, heavy: heavy, late: late, prefix: "p").parts.map(\.tested)
            }
            #expect(parts(heavy: ["b"]) == [["d"], ["a", "c"], ["b"]])
            #expect(parts(late: ["b", "d"]) == [["d"], ["a", "b", "c"]])
        }

        @Test func `a part takes next what adds least to what it holds, and no more than the bound`() {
            let nodes = [
                Self.node("a", 1, on: ["base"]), Self.node("b", 9), Self.node("c", 1, on: ["other"]), Self.node("base", 30), Self.node("other", 20),
            ]
            let plan = Plan(nodes: nodes, budget: 48, tested: ["a", "b", "c"], prefix: "p")
            #expect(plan.parts.map(\.tested) == [["a"], ["b", "c"]])
            #expect(plan.parts.map(\.members) == [["a", "base"], ["b", "c", "other"]])
            let few = Plan(nodes: nodes, budget: 1000, most: 2, tested: ["a", "b", "c"], prefix: "p")
            #expect(few.parts.map(\.tested) == [["a", "b"], ["c"]])
        }

        @Test func `a closure follows every dependency down, and a name of no repository is itself`() {
            let division = Self.division([Self.node("a", on: ["b"]), Self.node("b", on: ["c", "gone"]), Self.node("c", on: ["a"])])
            #expect(division.closure(of: "a") == ["a", "b", "c"])
            #expect(division.part("p", testing: ["gone"]) == .init(id: "p", tested: ["gone"], members: ["gone"], files: 5))
            #expect(division.outside(["gone"]).isEmpty)
        }

        @Test func `an address has as twins its name, its owner's and that of a fork of Apple's`() {
            #expect(Plan.Division.twins(at: "Apple/Swift-Log") == ["swift-log", "apple-swift-log"])
            #expect(Plan.Division.twins(at: "rule-forks/apple-swift-log") == ["apple-swift-log", "rule-forks-apple-swift-log", "swift-log"])
            #expect(Plan.Division.twins(at: "someone/apple-swift-log") == ["apple-swift-log", "someone-apple-swift-log"])
            #expect(Plan.Division.twins(at: "swift-log").isEmpty)
        }

        @Test func `a node and a plan read back from their JSON are the same`() throws {
            let sha = Git.Object.ID(rawValue: Swift.String(repeating: "a", count: 40))
            let node = Plan.Node(
                name: "a",
                kind: .atom,
                files: 7,
                dependencies: ["b"],
                sha: sha,
                platforms: ["linux", "macos"],
                target: "t",
                content: "c",
                nested: ["Tests"],
                outside: ["apple/swift-log"]
            )
            #expect(Plan.Node(json: node.json) == node)
            #expect(Plan.Node(json: Self.node("a").json) == Self.node("a"))
            var differing = Self.node("a")
            differing.differences = ["missing `A.b`: gone"]
            differing.baseline = sha
            #expect(Plan.Node(json: differing.json) == differing)
            #expect(Plan.Node(json: .object([("name", .string("a"))])) == Self.node("a", 0))
            let plan = Plan(nodes: [node], budget: 40, prefix: "p")
            #expect(Plan(json: plan.json) == plan)
            #expect(Plan(json: .object([])).parts.isEmpty)
            #expect(Plan.Part(json: .object([("id", .string("p"))])) == .init(id: "p", tested: [], members: [], files: 0))
        }

        @Test func `of two nodes of one name the later one's files count`() {
            let plan = Plan(nodes: [Self.node("a", 1), Self.node("a", 9)], budget: 40, prefix: "p")
            #expect(plan.parts == [.init(id: "p-1", tested: ["a"], members: ["a"], files: 14)])
        }

        @Test func `a node runs on the platforms it names, or on all`() {
            var node = Self.node("a")
            #expect(node.runs(on: "linux"))
            node.platforms = Plan.Node.platforms(#" "macos", 'windows',, "#)
            #expect(node.platforms == ["macos", "windows"])
            #expect(node.runs(on: "macos"))
            #expect(!node.runs(on: "linux"))
        }

        @Test func `what is owed goes first, in its part and among the parts`() {
            let parts: [Plan.Part] = [
                .init(id: "1", tested: ["a", "b"], members: [], files: 0), .init(id: "2", tested: ["c", "d", "e"], members: [], files: 0),
                .init(id: "3", tested: ["f"], members: [], files: 0),
            ]
            #expect(Plan.Part.first([], in: parts) == parts)
            let ordered = Plan.Part.first(["d", "e", "b"], in: parts)
            #expect(ordered.map(\.id) == ["2", "1", "3"])
            #expect(Plan.Part.first(["a", "c", "f"], in: parts).map(\.id) == ["1", "2", "3"])
            #expect(ordered.map(\.tested) == [["d", "e", "c"], ["b", "a"], ["f"]])
        }
    }
#endif
