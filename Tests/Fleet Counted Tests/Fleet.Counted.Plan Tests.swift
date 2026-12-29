#if Command
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.Plan Tests` {
        static let source = """
            public struct Leaf: Sendable { public init(size: Int) {} }
            public struct Branch: Sendable { public init(leaf: Leaf) {} }
            public struct Tree: Sendable {
                public init(branch: Branch) {}
                public func grow(name: String) -> Int { 0 }
            }
            public func alone(_ flag: Bool) -> Int { 0 }
            """

        static var plan: Fleet.Counted.Plan { Fleet.Counted.plan(Fleet.Counted.declarations(in: source), types: Fleet.Counted.types(in: source)) }

        @Test
        func `a value that is gone takes the values made from it, and their calls`() throws {
            let plan = Self.plan
            let leaf = try #require(plan.values.first { $0.type == "Leaf" })
            #expect(leaf.maker == nil)
            let kept = plan.removing(values: [leaf.name], calls: [])
            #expect(kept.calls.map(\.declaration) == ["Leaf.init(size:)", "alone(_:)"])
            #expect(kept.growth.isEmpty)
            #expect(kept.values.map(\.type).sorted() == ["Bool", "Int"])
            #expect(kept.refusals == plan.refusals)
        }

        @Test
        func `a value no call uses is dropped, one that another value uses is kept`() throws {
            let plan = Self.plan
            let kept = plan.removing(values: [], calls: Swift.Set(plan.calls.filter { $0.declaration != "Tree.init(branch:)" }.map(\.test)))
            #expect(kept.calls.map(\.declaration) == ["Tree.init(branch:)"])
            let types = kept.removing(values: [], calls: Swift.Set(kept.growth.map(\.test))).values.map(\.type)
            #expect(types == ["Int", "Leaf", "Branch"])
        }
    }
#endif
