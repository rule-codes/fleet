#if Command
    import Fleet
    import Fleet_Readme
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Readme.Clash Tests` {
        typealias Clash = Fleet.Readme.Clash

        static let ours = Fleet.Repository.Slug(owner: "rule-codes", name: "a")

        static func lines(_ clash: Clash, manifest: Fleet.Readme.Manifest = .init()) -> [Swift.String] {
            Fleet.Readme.beside(clash, repository: ours, package: "a", manifest: manifest)
        }

        @Test func `a statement gives the other package, its module and its alias`() throws {
            let stated = try Clash.stated("x/log Log Logs;x/time - -;x/kit Kit ours:OurKit", of: Self.ours)
            #expect(
                stated == [
                    .init(other: .init(owner: "x", name: "log"), module: "Log", alias: .theirs("Logs")),
                    .init(other: .init(owner: "x", name: "time"), module: nil, alias: .unknown),
                    .init(other: .init(owner: "x", name: "kit"), module: "Kit", alias: .ours("OurKit")),
                ]
            )
            #expect(stated.map(\.package) == ["log", "time", "kit"])
        }

        @Test(arguments: ["x/log Log", "x/log Log Logs Log more", "log Log Logs", "x/ Log Logs", "x/y/z Log Logs"])
        func `a statement with a part too few or too many, or without an address, is refused`(_ text: Swift.String) {
            #expect(throws: Fleet.Error.configuration("rule-codes/a states the clash \"\(text)\", which is not owner/repo Module Alias")) {
                try Clash.stated(text, of: Self.ours)
            }
        }

        @Test func `the clashes beneath a package come once each, in the order of module and address, and past what is no address`() throws {
            let takes = ["rule-codes/a": ["rule-codes/b", "rule-codes/c", "local"], "rule-codes/b": ["rule-codes/c", "rule-codes/a"]]
            let stated = ["rule-codes/a": "x/self Self S", "rule-codes/b": "y/log Log L;x/zip Zip Z;x/none - -", "rule-codes/c": "x/log Log L", "local": "x/local Local L"]
            let carried = try Clash.carried(by: Self.ours, takes: takes) { stated[$0] }
            #expect(carried.map(\.other.description) == ["x/none", "x/log", "y/log", "x/zip"])
            #expect(try Clash.carried(by: Self.ours, takes: [:]) { stated[$0] }.isEmpty)
        }

        @Test func `a clash of neither package name nor module says nothing`() {
            #expect(Self.lines(.init(other: .init(owner: "x", name: "log"), module: nil, alias: .unknown)).isEmpty)
        }

        @Test func `an alias on ours names the module where the package has no library`() {
            let lines = Self.lines(.init(other: .init(owner: "x", name: "log"), module: "Log", alias: .ours("OurLog")))
            #expect(lines.contains(#"`.product(name: "Log", package: "a", moduleAliases: ["Log": "OurLog"])`"#))
        }
    }
#endif
