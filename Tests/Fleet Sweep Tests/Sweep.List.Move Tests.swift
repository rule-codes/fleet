#if Command
    import Git
    import Fleet
    import Sweep
    import Version
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Sweep.List.Move Tests` {
        static func entry(_ name: Swift.String, _ digit: Swift.String, _ version: Swift.String? = nil, role: Sweep::Sweep.List.Role = .package) throws -> Sweep::Sweep.List.Entry {
            let sha = try #require(Git.Object.ID(rawValue: Swift.String(repeating: digit, count: 40)))
            return .init(name: name, commit: sha, role: role, version: version.flatMap(Version.Semantic.init(parsing:)))
        }

        static func list() throws -> Sweep::Sweep.List {
            try .init([entry("app", "a", role: .row), entry("x/one", "1", "1.0.0"), entry("x/two", "2"), entry("x/same", "3", "1.0.0")])
        }

        @Test func `the moves are the packages whose commit or version differ, those that went and those that came`() throws {
            let resolved = try [Self.entry("X/One", "1", "1.1.0"), Self.entry("x/same", "3", "1.0.0"), Self.entry("x/new", "4"), Self.entry("lib", "5", role: .row)]
            #expect(try Self.list().moves(to: resolved).map(\.name) == ["x/new", "x/one", "x/two"])
            #expect(try Self.list().moves(to: resolved, whole: false).map(\.name) == ["x/new", "x/one"])
        }

        @Test func `a move says what the list has, what a new user gets and how many take it`() throws {
            let old = try Self.entry("x/one", "1", "1.0.0")
            let new = try Self.entry("x/one", "2")
            let takers = "taken by 3 of the list's packages, themselves or beneath them"
            #expect(Sweep::Sweep.List.Move(name: "x/one", listed: old, resolved: new).line(takers: 3) == "x/one: the list has 1.0.0 (1111111), a new user gets no version (2222222); \(takers)")
            #expect(Sweep::Sweep.List.Move(name: "x/one", listed: old, resolved: nil).line(takers: 3) == "x/one: the list has 1.0.0 (1111111), a new user gets none; \(takers)")
            #expect(Sweep::Sweep.List.Move(name: "x/one", listed: nil, resolved: new).line(takers: 3) == "x/one: the list has none, a new user gets no version (2222222); \(takers)")
            #expect(Sweep::Sweep.List.Move(name: "x/one", listed: nil, resolved: nil).line(takers: 3) == "x/one")
        }
    }
#endif
