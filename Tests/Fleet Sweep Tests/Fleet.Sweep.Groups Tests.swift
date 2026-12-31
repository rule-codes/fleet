#if Command
    import JSON
    import Fleet
    import Fleet_Composition
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Groups Tests` {
        typealias Node = Fleet.Composition.Plan.Node

        @Test func `what is not in the graph is a member without a cost`() {
            let groups = Fleet.Sweep.Groups(nodes: [.init(name: "a", kind: .atom, files: 3, dependencies: ["gone"])], platform: "linux", budget: 10, most: 4)
            #expect(groups.parts == [.init(id: "linux-01", tested: ["a"], members: ["a", "gone"], files: 3)])
        }

        @Test func `the members of a package are all that it reaches, and its cost is that of all of them`() {
            let nodes: [Node] = [
                .init(name: "a", kind: .atom, files: 1, dependencies: ["b"]), .init(name: "b", kind: .atom, files: 2, dependencies: ["c", "a"]),
                .init(name: "c", kind: .atom, files: 4, dependencies: []),
            ]
            let groups = Fleet.Sweep.Groups(nodes: nodes, platform: "linux", budget: 10, most: 4, tested: ["a"])
            #expect(groups.parts == [.init(id: "linux-01", tested: ["a"], members: ["a", "b", "c"], files: 7)])
        }

        @Test func `packages of equal cost go by name, the first to the first group, and the tenth group has two digits`() {
            let nodes = (0..<11).reversed().map { Node(name: "n\($0 < 10 ? "0" : "")\($0)", kind: .atom, files: 5, dependencies: []) }
            let groups = Fleet.Sweep.Groups(nodes: nodes, platform: "linux", budget: 6, most: 10)
            #expect(groups.parts.map(\.id) == ["linux-01", "linux-02", "linux-03", "linux-04", "linux-05", "linux-06", "linux-07", "linux-08", "linux-09", "linux-10"])
            #expect(groups.parts.first?.tested == ["n00", "n10"])
            #expect(groups.parts.last?.tested == ["n09"])
        }

        @Test func `a cost past the largest number stays the largest number`() {
            let nodes: [Node] = [
                .init(name: "a", kind: .atom, files: .max, dependencies: ["b"]),
                .init(name: "b", kind: .atom, files: .max, dependencies: []),
            ]
            let groups = Fleet.Sweep.Groups(nodes: nodes, platform: "linux", budget: 1, most: 1)
            #expect(groups.parts == [.init(id: "linux-01", tested: ["a", "b"], members: ["a", "b"], files: .max)])
        }

        @Test func `the plan names each package that is excepted and why`() throws {
            let groups = Fleet.Sweep.Groups(nodes: [.init(name: "d", kind: .standard, files: 5, dependencies: [], platforms: ["macos"])], platform: "linux", budget: 1, most: 1)
            let excepted = groups.json["excepted"]
            #expect(excepted.serialize() == #"[{"name":"d","detail":"its inventory row names platforms without linux: macos"}]"#)
            #expect(groups.parts.map(\.id) == ["excepted"])
        }
    }
#endif
